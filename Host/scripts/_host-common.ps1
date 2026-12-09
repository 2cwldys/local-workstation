# Shared helpers for the Workstation Local host kit.
# Dot-source from a script:  . "$PSScriptRoot\_host-common.ps1"

$ErrorActionPreference = 'Stop'

$script:AgentUser      = 'aiagent'
$script:AgentHome      = Join-Path (Join-Path $env:SystemDrive 'Users') $script:AgentUser
$script:ExchangeDir    = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Workstation-Local-Exchange'
$script:SshdConfig     = Join-Path $env:ProgramData 'ssh\sshd_config'
$script:ProgramDataDir = Join-Path $env:ProgramData 'WorkstationLocal'
$script:FirewallRule   = 'Workstation Local SSH'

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

function Test-IsAdmin {
    $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Restart-Elevated {
    param(
        [Parameter(Mandatory)][string]$ScriptPath,
        [hashtable]$Parameters = @{}
    )

    $hostExe = (Get-Process -Id $PID).Path
    if (-not $hostExe) { $hostExe = 'powershell.exe' }

    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $ScriptPath))
    foreach ($key in $Parameters.Keys) {
        $value = $Parameters[$key]
        if ($value -is [System.Management.Automation.SwitchParameter]) {
            if ($value.IsPresent) { $argList += "-$key" }
        } elseif ($value -is [bool]) {
            if ($value) { $argList += "-$key" }
        } elseif ($value -is [array]) {
            foreach ($item in $value) {
                $argList += "-$key"
                $argList += ('"{0}"' -f $item)
            }
        } else {
            $argList += "-$key"
            $argList += ('"{0}"' -f ([string]$value))
        }
    }

    Write-Host 'Requesting administrator rights (approve the UAC prompt)...' -ForegroundColor Yellow
    Start-Process -FilePath $hostExe -Verb RunAs -ArgumentList $argList | Out-Null
}

function Get-CryptoRandomInt {
    param([Parameter(Mandatory)][int]$Max)
    $bytes = New-Object byte[] 4
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $rng.GetBytes($bytes)
    } finally {
        $rng.Dispose()
    }
    return [int]([BitConverter]::ToUInt32($bytes, 0) % $Max)
}

function New-StrongPassword {
    param([int]$Length = 24)

    $upper   = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    $lower   = 'abcdefghijkmnopqrstuvwxyz'
    $digits  = '23456789'
    $symbols = '!@#$%*-_=+?'
    $all     = $upper + $lower + $digits + $symbols

    $chars = New-Object System.Collections.Generic.List[char]
    $chars.Add($upper[(Get-CryptoRandomInt $upper.Length)])
    $chars.Add($lower[(Get-CryptoRandomInt $lower.Length)])
    $chars.Add($digits[(Get-CryptoRandomInt $digits.Length)])
    $chars.Add($symbols[(Get-CryptoRandomInt $symbols.Length)])
    while ($chars.Count -lt $Length) {
        $chars.Add($all[(Get-CryptoRandomInt $all.Length)])
    }

    for ($i = $chars.Count - 1; $i -gt 0; $i--) {
        $j = Get-CryptoRandomInt ($i + 1)
        $tmp = $chars[$i]; $chars[$i] = $chars[$j]; $chars[$j] = $tmp
    }

    return (-join $chars)
}

function Get-AllIPv4 {
    return @(
        Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object {
                $_.IPAddress -notlike '127.*' -and
                $_.IPAddress -notlike '169.254.*' -and
                $_.AddressState -eq 'Preferred'
            } |
            Select-Object -ExpandProperty IPAddress
    )
}

function Get-PrimaryIPv4 {
    $configs = Get-NetIPConfiguration -ErrorAction SilentlyContinue | Where-Object {
        $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up'
    }
    foreach ($config in $configs) {
        $address = $config.IPv4Address |
            Where-Object { $_.IPAddress -notlike '169.254.*' } |
            Select-Object -First 1
        if ($address) { return $address.IPAddress }
    }

    $fallback = Get-AllIPv4 | Select-Object -First 1
    if ($fallback) { return $fallback }
    return $null
}

function Save-ExchangeTextFile {
    param(
        [Parameter(Mandatory)][string]$BaseName,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Lines
    )

    New-Item -ItemType Directory -Path $script:ExchangeDir -Force | Out-Null

    # Ransomware protection in some antivirus products blocks overwriting a
    # file that a script created. Try the normal name first, then timestamped
    # names that the same protection usually allows.
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($BaseName)
    $ext = [System.IO.Path]::GetExtension($BaseName)
    $candidates = @(
        (Join-Path $script:ExchangeDir $BaseName),
        (Join-Path $script:ExchangeDir "$stem-$stamp$ext"),
        (Join-Path $script:ExchangeDir "$stem-$stamp-2$ext")
    )

    $lastError = $null
    foreach ($path in $candidates) {
        try {
            Set-Content -LiteralPath $path -Value $Lines -Encoding ASCII -ErrorAction Stop
            return $path
        } catch {
            $lastError = $_
        }
    }

    $detail = if ($lastError) { $lastError.Exception.Message } else { 'unknown error' }
    throw "Could not write $BaseName to $($script:ExchangeDir). $detail"
}

function Set-SshdSetting {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][string]$Value
    )

    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($line in (Get-Content -LiteralPath $Path)) { $lines.Add($line) }

    $matchIndex = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*Match\s') { $matchIndex = $i; break }
    }
    $limit = if ($matchIndex -ge 0) { $matchIndex } else { $lines.Count }

    $found = $false
    $pattern = '^\s*#?\s*' + [regex]::Escape($Key) + '\s+'
    for ($i = 0; $i -lt $limit; $i++) {
        if ($lines[$i] -match $pattern) {
            $lines[$i] = "$Key $Value"
            $found = $true
            break
        }
    }

    if (-not $found) {
        if ($matchIndex -ge 0) { $lines.Insert($matchIndex, "$Key $Value") }
        else { $lines.Add("$Key $Value") }
    }

    Set-Content -LiteralPath $Path -Value $lines -Encoding ASCII
}

function Get-SshdSettingValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Key
    )

    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $pattern = '^\s*' + [regex]::Escape($Key) + '\s+(\S+)'
    foreach ($line in (Get-Content -LiteralPath $Path)) {
        if ($line -match '^\s*Match\s') { break }
        if ($line -match $pattern) { return $matches[1] }
    }
    return $null
}
