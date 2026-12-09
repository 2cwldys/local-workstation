[CmdletBinding()]
param()

. "$PSScriptRoot\_client-common.ps1"

$config = Get-ClientConfig
$pubPath = "$($config.KeyPath).pub"

if (-not (Test-Path -LiteralPath $pubPath)) {
    Write-Fail "No public key found at $pubPath"
    Write-Warn 'Run 1-Setup-Client.cmd first.'
    exit 1
}

$pub = (Get-Content -LiteralPath $pubPath -Raw).Trim()

Write-Host ''
Write-Host ('=' * 72) -ForegroundColor Yellow
Write-Host ' THIS COMPUTER''S PUBLIC KEY' -ForegroundColor Yellow
Write-Host ('=' * 72) -ForegroundColor Yellow
Write-Host $pub -ForegroundColor White
Write-Host ('=' * 72) -ForegroundColor Yellow
Write-Host ''
Write-Host "Target:  $($config.Target)"
Write-Host "User:    $($config.User)"
Write-Host "Alias:   $($config.Alias)"
Write-Host "Key:     $($config.KeyPath)"
Write-Host ''

if ($config.Target) {
    $requestText = @"
WORKSTATION LOCAL - CLIENT PAIRING REQUEST
Client computer: $env:COMPUTERNAME
Target host:     $($config.Target)
User:            $($config.User)
Port:            $($config.Port)
Generated:       $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')

1. Copy this file to the host PC.
2. On the host, run Host\2-Pair-Client.cmd and select this file.
3. Back on this computer, run Client\2-Test-Connection.cmd.

Public key:
$pub
"@
    try {
        $requestPath = Save-PairingRequest -Content $requestText
        Write-Host "Pairing file: $requestPath" -ForegroundColor Gray
        Write-Host 'On the host, run Host\2-Pair-Client.cmd and select that file.' -ForegroundColor Cyan
    } catch {
        Write-Fail $_.Exception.Message
        Write-Host 'Allow this folder in your antivirus, or copy the public key manually.' -ForegroundColor Yellow
        exit 1
    }
} else {
    Write-Host 'Run 1-Setup-Client.cmd to set a target and create the pairing file.' -ForegroundColor Cyan
}
