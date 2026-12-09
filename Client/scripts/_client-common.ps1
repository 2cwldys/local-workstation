# Shared helpers for the Workstation Local client kit.
# Dot-source from a script:  . "$PSScriptRoot\_client-common.ps1"

$ErrorActionPreference = 'Stop'

$script:PackageRoot  = Split-Path -Parent $PSScriptRoot
$script:ConfigDir    = Join-Path $env:APPDATA 'WorkstationLocal'
$script:ConfigFile   = Join-Path $script:ConfigDir 'config.json'
$script:ExchangeDir  = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Workstation-Local-Exchange'
$script:DefaultAlias = 'workstation-local'
$script:DefaultUser  = 'aiagent'
$script:DefaultKey   = Join-Path (Join-Path $HOME '.ssh') 'workstation_local_agent'
$script:SshConfig    = Join-Path (Join-Path $HOME '.ssh') 'config'
$script:BeginMarker  = '# >>> Workstation Local >>>'
$script:EndMarker    = '# <<< Workstation Local <<<'

function Write-Step {
    param([string]$Message)
    Write-Host ''
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Ok {
    param([string]$Message)
    Write-Host "  [ok]   $Message" -ForegroundColor Green
}

function Write-Warn {
    param([string]$Message)
    Write-Host "  [warn] $Message" -ForegroundColor Yellow
}

function Write-Fail {
    param([string]$Message)
    Write-Host "  [fail] $Message" -ForegroundColor Red
}

function Get-SshExe {
    $cmd = Get-Command ssh -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidate = Join-Path $env:SystemRoot 'System32\OpenSSH\ssh.exe'
    if (Test-Path -LiteralPath $candidate) { return $candidate }
    return $null
}

function Get-ScpExe {
    $cmd = Get-Command scp -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidate = Join-Path $env:SystemRoot 'System32\OpenSSH\scp.exe'
    if (Test-Path -LiteralPath $candidate) { return $candidate }
    return $null
}

function Get-SshKeygenExe {
    $cmd = Get-Command ssh-keygen -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidate = Join-Path $env:SystemRoot 'System32\OpenSSH\ssh-keygen.exe'
    if (Test-Path -LiteralPath $candidate) { return $candidate }
    return $null
}

function New-AgentKey {
    param(
        [Parameter(Mandatory)][string]$KeyPath,
        [Parameter(Mandatory)][string]$Comment
    )

    $keygen = Get-SshKeygenExe
    if (-not $keygen) { throw 'ssh-keygen was not found.' }

    # Build the command line explicitly. Windows PowerShell 5.1 drops an empty
    # string argument, so "-N ''" lets "-q" become the passphrase. The raw
    # -N "" form is parsed as an empty argument by ssh-keygen on both 5.1 and 7.
    $escapedPath = $KeyPath.Replace('"', '\"')
    $escapedComment = $Comment.Replace('"', '\"')

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $keygen
    $startInfo.Arguments = '-t ed25519 -a 100 -f "' + $escapedPath + '" -C "' + $escapedComment + '" -N "" -q'
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.CreateNoWindow = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()

    $timedOut = $false
    if (-not $process.WaitForExit(20000)) {
        $timedOut = $true
        try { $process.Kill() } catch { }
    }
    $process.WaitForExit()

    $stdout = ''
    $stderr = ''
    try { $stdout = $stdoutTask.Result } catch { }
    try { $stderr = $stderrTask.Result } catch { }

    return [pscustomobject]@{
        ExitCode  = if ($timedOut) { 124 } else { $process.ExitCode }
        Output    = if ($stdout) { $stdout.Trim() } else { '' }
        ErrorText = if ($stderr) { $stderr.Trim() } else { '' }
        TimedOut  = $timedOut
    }
}

function Save-PairingRequest {
    param([Parameter(Mandatory)][string]$Content)

    New-Item -ItemType Directory -Path $script:ExchangeDir -Force | Out-Null

    # Some antivirus products protect the Desktop and refuse to overwrite a
    # newly created file. A fresh timestamped name usually succeeds, and the
    # host pairing script accepts any file name.
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $candidates = @(
        (Join-Path $script:ExchangeDir 'PAIR-REQUEST.txt'),
        (Join-Path $script:ExchangeDir "PAIR-REQUEST-$stamp.txt"),
        (Join-Path $script:ExchangeDir "PAIR-REQUEST-$stamp-2.txt")
    )

    $lastError = $null
    foreach ($path in $candidates) {
        try {
            Set-Content -LiteralPath $path -Value $Content -Encoding ASCII -ErrorAction Stop
            return $path
        } catch {
            $lastError = $_
        }
    }

    $detail = if ($lastError) { $lastError.Exception.Message } else { 'unknown error' }
    throw "Could not write a pairing request to $($script:ExchangeDir). $detail"
}

function Get-ClientConfig {
    $values = [ordered]@{
        Target  = ''
        User    = $script:DefaultUser
        Alias   = $script:DefaultAlias
        KeyPath = $script:DefaultKey
        Port    = 22
        Updated = $null
    }
    if (Test-Path -LiteralPath $script:ConfigFile) {
        try {
            $saved = Get-Content -LiteralPath $script:ConfigFile -Raw | ConvertFrom-Json
            foreach ($name in @($values.Keys)) {
                if ($saved.PSObject.Properties.Name -contains $name -and $saved.$name) {
                    $values[$name] = $saved.$name
                }
            }
        } catch {
            Write-Warn 'Could not read config.json; using defaults.'
        }
    }
    $values.Port = [int]$values.Port
    return [pscustomobject]$values
}

function Save-ClientConfig {
    param([Parameter(Mandatory)]$Config)
    New-Item -ItemType Directory -Path $script:ConfigDir -Force | Out-Null
    $Config.Updated = (Get-Date).ToString('o')
    $Config | ConvertTo-Json | Set-Content -LiteralPath $script:ConfigFile -Encoding UTF8
}

function Set-ManagedSshConfig {
    param(
        [string]$Alias,
        [string]$HostName,
        [string]$User,
        [int]$Port,
        [string]$KeyPath
    )

    $sshDir = Split-Path -Parent $script:SshConfig
    New-Item -ItemType Directory -Path $sshDir -Force | Out-Null

    if (Test-Path -LiteralPath $script:SshConfig) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        Copy-Item -LiteralPath $script:SshConfig -Destination "$($script:SshConfig).backup-$stamp" -Force
    }

    $existing = @()
    if (Test-Path -LiteralPath $script:SshConfig) {
        $existing = @(Get-Content -LiteralPath $script:SshConfig)
    }

    $output = New-Object System.Collections.Generic.List[string]
    $inBlock = $false
    foreach ($line in $existing) {
        $trim = $line.Trim()
        if ($trim -eq $script:BeginMarker) { $inBlock = $true; continue }
        if ($trim -eq $script:EndMarker) { $inBlock = $false; continue }
        if (-not $inBlock) { $output.Add($line) }
    }
    while ($output.Count -gt 0 -and -not $output[$output.Count - 1].Trim()) {
        $output.RemoveAt($output.Count - 1)
    }

    $keyForConfig = $KeyPath -replace '\\', '/'
    $output.Add('')
    $output.Add($script:BeginMarker)
    $output.Add("Host $Alias")
    $output.Add("    HostName $HostName")
    $output.Add("    User $User")
    $output.Add("    Port $Port")
    $output.Add("    IdentityFile `"$keyForConfig`"")
    $output.Add('    IdentitiesOnly yes')
    $output.Add('    ServerAliveInterval 30')
    $output.Add('    ServerAliveCountMax 3')
    $output.Add('    TCPKeepAlive yes')
    $output.Add('    StrictHostKeyChecking accept-new')
    $output.Add($script:EndMarker)

    Set-Content -LiteralPath $script:SshConfig -Value $output -Encoding ASCII
}

function Repair-KeyAcl {
    param([Parameter(Mandatory)][string]$KeyPath)
    if (-not (Test-Path -LiteralPath $KeyPath)) { return }
    & icacls.exe $KeyPath /inheritance:r /grant:r "$($env:USERDOMAIN)\$($env:USERNAME):(F)" "SYSTEM:(F)" "BUILTIN\Administrators:(F)" | Out-Null
}

function Invoke-Captured {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$Arguments = @(),
        [int]$TimeoutMs = 20000
    )

    # Use .NET redirection with async reads and a hard timeout. Start-Process -Wait
    # can block forever if a native tool waits on a prompt or a stuck socket.
    $quoted = foreach ($arg in $Arguments) {
        if ($arg -match '[\s"]') { '"' + ($arg -replace '"', '\"') + '"' } else { $arg }
    }

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $FilePath
    $startInfo.Arguments = ($quoted -join ' ')
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.CreateNoWindow = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    [void]$process.Start()

    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()

    $timedOut = $false
    if (-not $process.WaitForExit($TimeoutMs)) {
        $timedOut = $true
        try { $process.Kill() } catch { }
    }
    $process.WaitForExit()

    $stdout = ''
    $stderr = ''
    try { $stdout = $stdoutTask.Result } catch { }
    try { $stderr = $stderrTask.Result } catch { }
    $exitCode = if ($timedOut) { 124 } else { $process.ExitCode }

    return [pscustomobject]@{
        Output    = if ($stdout) { $stdout.Trim() } else { '' }
        ErrorText = if ($stderr) { $stderr.Trim() } else { '' }
        ExitCode  = $exitCode
        TimedOut  = $timedOut
    }
}

function Test-TcpPort {
    param(
        [Parameter(Mandatory)][string]$ComputerName,
        [Parameter(Mandatory)][int]$Port,
        [int]$TimeoutMs = 3000
    )
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $async = $client.BeginConnect($ComputerName, $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne($TimeoutMs)) { return $false }
        $client.EndConnect($async)
        return $true
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}
