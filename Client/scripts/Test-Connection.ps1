[CmdletBinding()]
param(
    [switch]$Pause
)

. "$PSScriptRoot\_client-common.ps1"

$config  = Get-ClientConfig
$results = New-Object System.Collections.Generic.List[object]

function Add-Result {
    param([string]$Check, [string]$Status, [string]$Detail)
    $results.Add([pscustomobject]@{ Check = $Check; Status = $Status; Detail = $Detail }) | Out-Null
}

Write-Step 'Testing the link'

if ($config.Target) {
    Add-Result 'Target' 'PASS' "$($config.Target):$($config.Port) as $($config.User)"
} else {
    Add-Result 'Target' 'FAIL' 'No target configured; run 1-Setup-Client.cmd'
}

$ssh = Get-SshExe
if ($ssh) {
    Add-Result 'SSH client' 'PASS' $ssh
} else {
    Add-Result 'SSH client' 'FAIL' 'ssh.exe not found'
}

$keyPath = $config.KeyPath
if (Test-Path -LiteralPath $keyPath) {
    Add-Result 'Private key' 'PASS' $keyPath
} else {
    Add-Result 'Private key' 'FAIL' "Missing: $keyPath"
}

$configFile = $script:SshConfig
$hasBlock = $false
if (Test-Path -LiteralPath $configFile) {
    $hasBlock = (Select-String -LiteralPath $configFile -Pattern ('^Host\s+' + [regex]::Escape($config.Alias)) -Quiet)
}
if ($hasBlock) {
    Add-Result 'SSH config' 'PASS' "Host $($config.Alias) is configured"
} else {
    Add-Result 'SSH config' 'FAIL' 'Run 1-Setup-Client.cmd first'
}

$reachable = $false
if ($config.Target) {
    $reachable = Test-TcpPort -ComputerName $config.Target -Port $config.Port -TimeoutMs 4000
}
if ($reachable) {
    Add-Result 'TCP port' 'PASS' "$($config.Target):$($config.Port) is open"
} else {
    Add-Result 'TCP port' 'FAIL' "$($config.Target):$($config.Port) is not reachable"
}

$sshOk = $false
if ($ssh -and $config.Target -and $reachable) {
    $login = Invoke-Captured -FilePath $ssh -TimeoutMs 15000 `
        -Arguments @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=8', $config.Alias, 'hostname; whoami')
    if ($login.ExitCode -eq 0 -and $login.Output) {
        $sshOk = $true
        Add-Result 'SSH key login' 'PASS' ($login.Output -replace "`r?`n", ' / ')
    } else {
        $detail = 'Key not authorized, or the host refused the login'
        if ($login.TimedOut) { $detail = 'The SSH login check timed out' }
        Add-Result 'SSH key login' 'FAIL' $detail
    }
} elseif ($ssh -and $config.Target) {
    Add-Result 'SSH key login' 'FAIL' "Skipped because TCP $($config.Port) is not reachable"
}

if ($sshOk) {
    Add-Result 'Remote workspace' 'PASS' 'C:\Users\aiagent\workspace'
}

Write-Host ''
$results | Format-Table -AutoSize Check, Status, Detail | Out-String -Width 170 | Write-Host

$fails = @($results | Where-Object { $_.Status -eq 'FAIL' })
$warns = @($results | Where-Object { $_.Status -eq 'WARN' })
Write-Host ("Summary: {0} pass, {1} warn, {2} fail" -f `
    @($results | Where-Object { $_.Status -eq 'PASS' }).Count, $warns.Count, $fails.Count)

if ($fails.Count -gt 0) {
    Write-Host ''
    Write-Host 'Fix the FAIL items, then run this test again.' -ForegroundColor Yellow
    if (-not $sshOk) {
        Write-Host 'If pairing is new, run Host\2-Pair-Client.cmd on the host first.' -ForegroundColor Yellow
    }
    if ($Pause) { [void](Read-Host 'Press Enter to close') }
    exit 1
}

Write-Host ''
Write-Host 'The link is ready. Run 3-Connect.cmd to work on the host.' -ForegroundColor Green

if ($Pause) {
    Write-Host ''
    Write-Host 'Press Enter to close...' -ForegroundColor DarkGray
    [void](Read-Host)
}
