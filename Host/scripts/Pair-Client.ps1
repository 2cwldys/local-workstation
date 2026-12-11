[CmdletBinding()]
param(
    [string]$RequestFile,
    [string]$PublicKey,
    [switch]$Pause
)

. "$PSScriptRoot\_host-common.ps1"
if (-not (Test-IsAdmin)) { Restart-Elevated -ScriptPath $PSCommandPath -Parameters $PSBoundParameters; exit }

Write-Host ''
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ' Local Workstation - pair a client' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan

if (-not $RequestFile -and -not $PublicKey) {
    Write-Host ''
    Write-Host 'Select the PAIR-REQUEST.txt file created on the client PC.' -ForegroundColor Yellow
    Write-Host 'Or press Enter to paste the public key line instead.' -ForegroundColor Gray
    $RequestFile = Read-Host 'Path to PAIR-REQUEST.txt'
    if (-not $RequestFile) {
        $PublicKey = Read-Host 'Public key line'
    }
}

if ($PublicKey) {
    # The key is public. Passing it directly is useful when an automation
    # already has the client's .pub file or the key is on the clipboard.
    $content = $PublicKey
} else {
    $RequestFile = $RequestFile.Trim().Trim('"').Trim("'")

    if (-not (Test-Path -LiteralPath $RequestFile)) {
        Write-Fail "File not found: $RequestFile"
        if ($Pause) { [void](Read-Host 'Press Enter to close') }
        exit 1
    }

    $content = Get-Content -LiteralPath $RequestFile -Raw
}
$keys = @()
foreach ($line in ($content -split "`r?`n")) {
    $line = $line.Trim()
    if (-not $line) { continue }
    if ($line -match '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com)\s+[A-Za-z0-9+/=]+') {
        $keys += $line
    }
}

if ($keys.Count -eq 0) {
    Write-Fail 'No valid OpenSSH public key was found in that file.'
    Write-Host '  Expected a line starting with ssh-ed25519 or ssh-rsa.' -ForegroundColor Gray
    if ($Pause) { [void](Read-Host 'Press Enter to close') }
    exit 1
}

$profileDir = $script:AgentHome
$sshDir = Join-Path $profileDir '.ssh'
$keyFile = Join-Path $sshDir 'authorized_keys'

if (-not (Test-Path -LiteralPath $sshDir)) {
    Write-Fail "The agent account is not set up. Run Host\1-Setup-Host.cmd first."
    if ($Pause) { [void](Read-Host 'Press Enter to close') }
    exit 1
}

if (-not (Test-Path -LiteralPath $keyFile)) {
    New-Item -ItemType File -Path $keyFile -Force | Out-Null
}

$existingKeys = @(Get-Content -LiteralPath $keyFile -ErrorAction SilentlyContinue)
$added = 0
foreach ($key in $keys) {
    if ($existingKeys -notcontains $key) {
        Add-Content -LiteralPath $keyFile -Value $key -Encoding ASCII
        $added++
        Write-Ok 'Added a public key to authorized_keys.'
    } else {
        Write-Ok 'That public key is already authorized.'
    }
}

& icacls.exe $sshDir /inheritance:r /grant:r "$($env:COMPUTERNAME)\$($script:AgentUser):(OI)(CI)F" "SYSTEM:(OI)(CI)F" "BUILTIN\Administrators:(OI)(CI)F" | Out-Null
& icacls.exe $keyFile /inheritance:r /grant:r "$($env:COMPUTERNAME)\$($script:AgentUser):F" "SYSTEM:F" "BUILTIN\Administrators:F" | Out-Null

$sshKeygen = Join-Path $env:SystemRoot 'System32\OpenSSH\ssh-keygen.exe'
if (Test-Path -LiteralPath $sshKeygen) {
    $fingerprints = & $sshKeygen -lf $keyFile 2>$null
    if ($fingerprints) {
        Write-Host ''
        Write-Host 'Authorized keys:' -ForegroundColor Cyan
        $fingerprints | ForEach-Object { Write-Host "  $_" }
    }
}

Write-Host ''
if ($added -gt 0) {
    Write-Host 'Paired.' -ForegroundColor Green
} else {
    Write-Host 'No new key was added.' -ForegroundColor Yellow
}
Write-Host 'Next: on the client PC run Client\2-Test-Connection.cmd.' -ForegroundColor Cyan

if ($Pause) {
    Write-Host ''
    Write-Host 'Press Enter to close...' -ForegroundColor DarkGray
    [void](Read-Host)
}
