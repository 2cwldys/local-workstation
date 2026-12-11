[CmdletBinding()]
param(
    [switch]$Demote,
    [switch]$Pause
)

. "$PSScriptRoot\_host-common.ps1"
if (-not (Test-IsAdmin)) { Restart-Elevated -ScriptPath $PSCommandPath -Parameters $PSBoundParameters; exit }

Write-Host ''
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ' Local Workstation - host setup' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ' This PC will accept SSH connections from the local network.' -ForegroundColor DarkGray

Write-Step 'OpenSSH Server'
$capabilityName = 'OpenSSH.Server~~~~0.0.1.0'
$capability = Get-WindowsCapability -Online -Name $capabilityName -ErrorAction SilentlyContinue
if (-not $capability) {
    Write-Fail 'The OpenSSH Server capability was not found on this Windows edition.'
    Write-Host '  Install it from Settings > Apps > Optional features > Add a feature.' -ForegroundColor Gray
    if ($Pause) { [void](Read-Host 'Press Enter to close') }
    exit 1
}

if ($capability.State -ne 'Installed') {
    Write-Host '  Installing OpenSSH Server (this can take a minute)...' -ForegroundColor Gray
    Add-WindowsCapability -Online -Name $capabilityName | Out-Null
    $capability = Get-WindowsCapability -Online -Name $capabilityName
    if ($capability.State -ne 'Installed') {
        Write-Fail 'OpenSSH Server did not install. Check Windows Update or add it manually.'
        if ($Pause) { [void](Read-Host 'Press Enter to close') }
        exit 1
    }
}
Write-Ok 'OpenSSH Server is installed.'

Set-Service -Name sshd -StartupType Automatic
Start-Service -Name sshd
Write-Ok "sshd is running and set to Automatic."

$sshRegistry = 'HKLM:\SOFTWARE\OpenSSH'
if (-not (Test-Path -LiteralPath $sshRegistry)) {
    New-Item -Path $sshRegistry -Force | Out-Null
}
$defaultShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
New-ItemProperty -Path $sshRegistry -Name DefaultShell -Value $defaultShell `
    -PropertyType String -Force | Out-Null
Write-Ok 'Default SSH shell is Windows PowerShell.'

Write-Step 'Firewall (local subnet only)'
$existingRule = Get-NetFirewallRule -DisplayName $script:FirewallRule -ErrorAction SilentlyContinue
if ($existingRule) {
    Remove-NetFirewallRule -DisplayName $script:FirewallRule -ErrorAction SilentlyContinue
}
New-NetFirewallRule -DisplayName $script:FirewallRule `
    -Direction Inbound -Action Allow -Protocol TCP -LocalPort 22 `
    -RemoteAddress LocalSubnet -Profile Any -EdgeTraversalPolicy Block | Out-Null

foreach ($name in @('OpenSSH SSH Server (sshd)', 'OpenSSH SSH Server')) {
    Get-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue |
        Disable-NetFirewallRule -ErrorAction SilentlyContinue
}
Write-Ok 'TCP 22 is allowed from LocalSubnet only.'

Write-Step "Agent account ($($script:AgentUser))"
$user = Get-LocalUser -Name $script:AgentUser -ErrorAction SilentlyContinue
$created = $false
$oneTimePassword = $null
$securePassword = $null

if (-not $user) {
    $oneTimePassword = New-StrongPassword -Length 24
    $securePassword = ConvertTo-SecureString $oneTimePassword -AsPlainText -Force
    New-LocalUser -Name $script:AgentUser `
        -Password $securePassword `
        -FullName 'Workstation Agent' `
        -Description 'Standard account for local workstation access' `
        -PasswordNeverExpires `
        -AccountNeverExpires | Out-Null
    $created = $true
    Write-Ok "Created standard user $($script:AgentUser)."
} else {
    Write-Ok "User $($script:AgentUser) already exists."
    if (-not $user.Enabled) {
        Enable-LocalUser -Name $script:AgentUser
        Write-Ok 'The account was disabled; it is now enabled.'
    }
}

$adminMembers = @(Get-LocalGroupMember -Group 'Administrators' -ErrorAction SilentlyContinue)
$isAdminMember = $false
foreach ($member in $adminMembers) {
    if ($member.Name -ieq "$env:COMPUTERNAME\$($script:AgentUser)") { $isAdminMember = $true; break }
}

if ($isAdminMember) {
    if ($Demote) {
        Remove-LocalGroupMember -Group 'Administrators' -Member "$env:COMPUTERNAME\$($script:AgentUser)"
        Write-Warn "$($script:AgentUser) was removed from Administrators."
    } else {
        Write-Fail "$($script:AgentUser) is an administrator. Remove it, or re-run with -Demote."
        if ($Pause) { [void](Read-Host 'Press Enter to close') }
        exit 1
    }
} else {
    Write-Ok "$($script:AgentUser) is not an administrator."
}

$profileInitialized = $false
if ($created -and $securePassword) {
    try {
        $startInfo = New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
        $startInfo.Arguments = '/c exit 0'
        $startInfo.UserName = $script:AgentUser
        $startInfo.Domain = $env:COMPUTERNAME
        $startInfo.Password = $securePassword
        $startInfo.UseShellExecute = $false
        $startInfo.LoadUserProfile = $true
        $startInfo.CreateNoWindow = $true
        $process = [System.Diagnostics.Process]::Start($startInfo)
        $process.WaitForExit()
        $profileInitialized = ($process.ExitCode -eq 0)
    } catch {
        Write-Warn "Could not pre-initialize the profile: $($_.Exception.Message)"
    }
}

$profileDir = $script:AgentHome
if (-not (Test-Path -LiteralPath $profileDir)) {
    New-Item -ItemType Directory -Path $profileDir -Force | Out-Null
    & icacls.exe $profileDir /grant "$($env:COMPUTERNAME)\$($script:AgentUser):(OI)(CI)F" | Out-Null
    Write-Warn "Created $profileDir manually. The profile will finish initializing at first logon."
} elseif (-not $profileInitialized -and $created) {
    Write-Warn 'The profile folder already existed; leaving its permissions unchanged.'
}

$sshDir       = Join-Path $profileDir '.ssh'
$workspaceDir = Join-Path $profileDir 'workspace'
$logsDir      = Join-Path $profileDir 'logs'
foreach ($dir in @($sshDir, $workspaceDir, $logsDir)) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
}

$keyFile = Join-Path $sshDir 'authorized_keys'
if (-not (Test-Path -LiteralPath $keyFile)) {
    New-Item -ItemType File -Path $keyFile -Force | Out-Null
}

& icacls.exe $sshDir /inheritance:r /grant:r "$($env:COMPUTERNAME)\$($script:AgentUser):(OI)(CI)F" "SYSTEM:(OI)(CI)F" "BUILTIN\Administrators:(OI)(CI)F" | Out-Null
& icacls.exe $keyFile /inheritance:r /grant:r "$($env:COMPUTERNAME)\$($script:AgentUser):F" "SYSTEM:F" "BUILTIN\Administrators:F" | Out-Null
Write-Ok "Workspace: $workspaceDir"
Write-Ok "Logs:      $logsDir"

Write-Step 'Host information'
$primaryIp = Get-PrimaryIPv4
$allIps = @(Get-AllIPv4)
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
    Write-Ok "Address: $(if ($primaryIp) { $primaryIp } else { '<none>' })"
    Write-Ok "Info file: $infoPath"
} catch {
    Write-Warn $_.Exception.Message
    Write-Warn 'Copy the address above manually if the file cannot be written.'
}

& "$PSScriptRoot\Test-Host.ps1" -NoExitCode

if ($oneTimePassword) {
    Write-Host ''
    Write-Host '============================================================' -ForegroundColor Yellow
    Write-Host ' ONE-TIME PASSWORD FOR aiagent - STORE IT NOW' -ForegroundColor Yellow
    Write-Host "   $oneTimePassword" -ForegroundColor White
    Write-Host ' SSH will normally use the key, not this password.' -ForegroundColor Yellow
    Write-Host '============================================================' -ForegroundColor Yellow
}

Write-Host ''
Write-Host 'Next steps:' -ForegroundColor Cyan
Write-Host '  1. On the client PC, run Client\1-Setup-Client.cmd.'
Write-Host '     Enter the Address shown above.'
Write-Host '  2. Copy PAIR-REQUEST.txt from the client Desktop to this PC.'
Write-Host '  3. Run Host\2-Pair-Client.cmd and select that file.'
Write-Host '  4. After the client test passes, run Host\3-Harden-SSH.cmd.'

if ($Pause) {
    Write-Host ''
    Write-Host 'Press Enter to close...' -ForegroundColor DarkGray
    [void](Read-Host)
}
