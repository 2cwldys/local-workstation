[CmdletBinding()]
param(
    [switch]$NoExitCode,
    [switch]$Pause
)

. "$PSScriptRoot\_host-common.ps1"
if (-not (Test-IsAdmin)) { Restart-Elevated -ScriptPath $PSCommandPath -Parameters $PSBoundParameters; exit }

$results = New-Object System.Collections.Generic.List[object]

function Add-Result {
    param([string]$Check, [string]$Status, [string]$Detail)
    $results.Add([pscustomobject]@{ Check = $Check; Status = $Status; Detail = $Detail }) | Out-Null
}

Write-Step 'Host readiness checks'

$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
if ($os) {
    Add-Result 'Operating system' 'INFO' ("$($os.Caption) build $($os.BuildNumber)")
}

$capability = Get-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' -ErrorAction SilentlyContinue
if ($capability -and $capability.State -eq 'Installed') {
    Add-Result 'OpenSSH Server' 'PASS' 'Installed'
} else {
    Add-Result 'OpenSSH Server' 'FAIL' 'Not installed'
}

$service = Get-Service -Name sshd -ErrorAction SilentlyContinue
if ($service -and $service.Status -eq 'Running') {
    Add-Result 'sshd service' 'PASS' "Running, $($service.StartType)"
} else {
    Add-Result 'sshd service' 'FAIL' 'Not installed or not running'
}

$listener = Get-NetTCPConnection -LocalPort 22 -State Listen -ErrorAction SilentlyContinue
if ($listener) {
    Add-Result 'SSH listener' 'PASS' 'TCP 22 is listening'
} else {
    Add-Result 'SSH listener' 'FAIL' 'No TCP 22 listener'
}

$rule = Get-NetFirewallRule -DisplayName $script:FirewallRule -ErrorAction SilentlyContinue
if ($rule) {
    $addresses = @((Get-NetFirewallAddressFilter -AssociatedNetFirewallRule $rule -ErrorAction SilentlyContinue).RemoteAddress)
    if ($rule.Enabled -eq 'True' -and ($addresses -contains 'LocalSubnet')) {
        Add-Result 'Firewall scope' 'PASS' 'LocalSubnet only'
    } else {
        Add-Result 'Firewall scope' 'WARN' ("Enabled=$($rule.Enabled); RemoteAddress=" + ($addresses -join ', '))
    }
} else {
    $visible = @(Get-NetFirewallRule -ErrorAction SilentlyContinue)
    if ($visible.Count -eq 0) {
        Add-Result 'Firewall scope' 'WARN' 'Firewall rules are not readable in this session'
    } else {
        Add-Result 'Firewall scope' 'FAIL' 'Scoped rule not found'
    }
}

$user = Get-LocalUser -Name $script:AgentUser -ErrorAction SilentlyContinue
if ($user -and $user.Enabled) {
    $adminMembers = @(Get-LocalGroupMember -Group 'Administrators' -ErrorAction SilentlyContinue)
    $isAdmin = $false
    foreach ($member in $adminMembers) {
        if ($member.Name -ieq "$env:COMPUTERNAME\$($script:AgentUser)") { $isAdmin = $true; break }
    }
    if ($isAdmin) {
        Add-Result 'Agent account' 'FAIL' "$($script:AgentUser) is an administrator"
    } else {
        Add-Result 'Agent account' 'PASS' "$($script:AgentUser), standard user"
    }
} else {
    Add-Result 'Agent account' 'FAIL' "$($script:AgentUser) is missing or disabled"
}

$keyFile = Join-Path (Join-Path $script:AgentHome '.ssh') 'authorized_keys'
$keyCount = 0
if (Test-Path -LiteralPath $keyFile) {
    $keyCount = @(
        Get-Content -LiteralPath $keyFile -ErrorAction SilentlyContinue |
            Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') }
    ).Count
}
if ($keyCount -gt 0) {
    Add-Result 'Authorized keys' 'PASS' "$keyCount key(s)"
} else {
    Add-Result 'Authorized keys' 'WARN' 'No client key paired yet'
}

$passwordAuth = Get-SshdSettingValue -Path $script:SshdConfig -Key 'PasswordAuthentication'
if ($passwordAuth -eq 'no') {
    Add-Result 'Password auth' 'PASS' 'Disabled'
} elseif ($passwordAuth -eq 'yes') {
    Add-Result 'Password auth' 'WARN' 'Enabled until Host\3-Harden-SSH.cmd runs'
} else {
    Add-Result 'Password auth' 'WARN' 'Default (enabled) until hardening'
}

$pendingReboot = $false
foreach ($path in @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
)) {
    if (Test-Path -LiteralPath $path) { $pendingReboot = $true }
}
if ($pendingReboot) {
    Add-Result 'Pending reboot' 'WARN' 'Reboot before testing remote access'
} else {
    Add-Result 'Pending reboot' 'PASS' 'None'
}

$primaryIp = Get-PrimaryIPv4
if ($primaryIp) {
    Add-Result 'Host address' 'INFO' $primaryIp
} else {
    Add-Result 'Host address' 'WARN' 'No IPv4 address found'
}

Write-Host ''
$results | Format-Table -AutoSize Check, Status, Detail | Out-String -Width 160 | Write-Host

$fails = @($results | Where-Object { $_.Status -eq 'FAIL' })
$warns = @($results | Where-Object { $_.Status -eq 'WARN' })
Write-Host ("Summary: {0} pass, {1} warn, {2} fail" -f `
    @($results | Where-Object { $_.Status -eq 'PASS' }).Count, $warns.Count, $fails.Count)

try {
    New-Item -ItemType Directory -Path $script:ProgramDataDir -Force | Out-Null
    $report = Join-Path $script:ProgramDataDir ('host-report-{0}.txt' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $results | Format-Table -AutoSize | Out-String -Width 160 | Set-Content -LiteralPath $report -Encoding UTF8
    Write-Host "Report: $report" -ForegroundColor DarkGray
} catch {
    Write-Warn "Could not write the report: $($_.Exception.Message)"
}

if ($fails.Count -gt 0 -and -not $NoExitCode) {
    if ($Pause) { [void](Read-Host 'Press Enter to close') }
    exit 1
}

if ($Pause) {
    Write-Host ''
    Write-Host 'Press Enter to close...' -ForegroundColor DarkGray
    [void](Read-Host)
}
