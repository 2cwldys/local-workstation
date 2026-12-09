[CmdletBinding()]
param()

. "$PSScriptRoot\_client-common.ps1"

$config = Get-ClientConfig
if (-not (Test-Path -LiteralPath $config.KeyPath)) {
    Write-Fail "Private key not found: $($config.KeyPath)"
    Write-Warn 'Run 1-Setup-Client.cmd first.'
    exit 1
}

Repair-KeyAcl -KeyPath $config.KeyPath
Write-Ok "Key permissions repaired: $($config.KeyPath)"
Write-Host 'Only your account, SYSTEM, and Administrators can read it.' -ForegroundColor Gray
