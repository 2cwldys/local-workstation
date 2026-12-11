[CmdletBinding()]
param(
    [switch]$WriteFile,
    [switch]$Pause
)

. "$PSScriptRoot\_host-common.ps1"

Write-Host ''
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ' Local Workstation - host information' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan

$primaryIp = Get-PrimaryIPv4
$allIps = @(Get-AllIPv4)
$service = Get-Service -Name sshd -ErrorAction SilentlyContinue
$listener = Get-NetTCPConnection -LocalPort 22 -State Listen -ErrorAction SilentlyContinue

Write-Host ''
Write-Host "Computer name : $env:COMPUTERNAME"
Write-Host "SSH user      : $($script:AgentUser)"
Write-Host "Primary IPv4  : $(if ($primaryIp) { $primaryIp } else { '<none>' })"
Write-Host "All IPv4      : $($allIps -join ', ')"
Write-Host "sshd          : $(if ($service) { "$($service.Status), $($service.StartType)" } else { 'not installed' })"
Write-Host "TCP 22        : $(if ($listener) { 'listening' } else { 'not listening' })"

try {
    $rule = Get-NetFirewallRule -DisplayName $script:FirewallRule -ErrorAction Stop
    $addresses = @((Get-NetFirewallAddressFilter -AssociatedNetFirewallRule $rule).RemoteAddress)
    Write-Host "Firewall rule : $($rule.Enabled); $($addresses -join ', ')"
} catch {
    Write-Host 'Firewall rule : not readable without administrator rights'
}

$keyFile = Join-Path (Join-Path $script:AgentHome '.ssh') 'authorized_keys'
$keyCount = 0
if (Test-Path -LiteralPath $keyFile) {
    $keyCount = @(
        Get-Content -LiteralPath $keyFile -ErrorAction SilentlyContinue |
            Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') }
    ).Count
}
Write-Host "Client keys   : $keyCount"

$passwordAuth = Get-SshdSettingValue -Path $script:SshdConfig -Key 'PasswordAuthentication'
Write-Host "Password auth : $(if ($passwordAuth) { $passwordAuth } else { 'default (enabled)' })"

if ($WriteFile) {
    $infoLines = @(
        'LOCAL WORKSTATION - HOST INFORMATION'
        ('Generated: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
        ('Computer name: ' + $env:COMPUTERNAME)
        ('SSH user: ' + $script:AgentUser)
        ('Address: ' + $(if ($primaryIp) { $primaryIp } else { '<no IPv4 address found>' }))
        ('All IPv4 addresses: ' + ($allIps -join ', '))
        'Port: 22'
        ''
        'Enter the Address above in Client\1-Setup-Client.cmd.'
        'If the address changes, run Host\4-Show-Host-Info.cmd to refresh this file.'
    )
    try {
        $infoPath = Save-ExchangeTextFile -BaseName 'HOST-INFO.txt' -Lines $infoLines
        Write-Host ''
        Write-Ok "Updated: $infoPath"
    } catch {
        Write-Fail $_.Exception.Message
        Write-Host 'Allow the Desktop exchange folder in your antivirus, or copy the address above manually.' -ForegroundColor Yellow
    }
}

if ($Pause) {
    Write-Host ''
    Write-Host 'Press Enter to close...' -ForegroundColor DarkGray
    [void](Read-Host)
}
