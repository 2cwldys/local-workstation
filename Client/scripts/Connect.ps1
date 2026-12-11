[CmdletBinding()]
param()

. "$PSScriptRoot\_client-common.ps1"

$config = Get-ClientConfig
$ssh = Get-SshExe
$scp = Get-ScpExe

function Pause-Menu {
    [void](Read-Host 'Press Enter to continue')
}

function Invoke-MenuScript {
    param([Parameter(Mandatory)][string]$Name)

    # Run the child in a separate PowerShell process. Several scripts use
    # "exit 1" on failure, which would otherwise close this menu.
    $shell = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path -LiteralPath $shell)) { $shell = 'powershell.exe' }
    & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $Name)
}

function Show-Menu {
    Write-Host ''
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host ' Local Workstation' -ForegroundColor Cyan
    Write-Host " Target: $($config.Target) as $($config.User) (Host $($config.Alias))" -ForegroundColor DarkGray
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host '  1  Test the connection'
    Write-Host '  2  Open an SSH shell'
    Write-Host '  3  Run a remote command'
    Write-Host '  4  Copy a file TO the host'
    Write-Host '  5  Copy a file FROM the host'
    Write-Host '  6  Show this computer''s public key'
    Write-Host '  7  Repair SSH key permissions'
    Write-Host '  8  Change target / re-run setup'
    Write-Host '  0  Exit'
    Write-Host ''
}

$running = $true
while ($running) {
    Show-Menu
    $choice = Read-Host 'Choose'

    switch ($choice) {
        '1' {
            Invoke-MenuScript 'Test-Connection.ps1'
            Pause-Menu
        }
        '2' {
            if (-not $ssh) { Write-Fail 'ssh.exe was not found.'; Pause-Menu; break }
            if (-not $config.Target) { Write-Fail 'No target configured. Choose option 8.'; Pause-Menu; break }
            Write-Host "Opening SSH shell. Type 'exit' to return." -ForegroundColor DarkGray
            & $ssh $config.Alias
            Pause-Menu
        }
        '3' {
            if (-not $ssh) { Write-Fail 'ssh.exe was not found.'; Pause-Menu; break }
            if (-not $config.Target) { Write-Fail 'No target configured. Choose option 8.'; Pause-Menu; break }
            $command = Read-Host 'Remote command'
            if ($command) {
                & $ssh $config.Alias $command
            }
            Pause-Menu
        }
        '4' {
            if (-not $scp) { Write-Fail 'scp.exe was not found.'; Pause-Menu; break }
            if (-not $config.Target) { Write-Fail 'No target configured. Choose option 8.'; Pause-Menu; break }
            $localPath = Read-Host 'Local file path'
            if ($localPath -and (Test-Path -LiteralPath $localPath)) {
                $remote = '{0}:C:/Users/{1}/workspace/' -f $config.Alias, $config.User
                & $scp $localPath $remote
            } else {
                Write-Warn 'That local file was not found.'
            }
            Pause-Menu
        }
        '5' {
            if (-not $scp) { Write-Fail 'scp.exe was not found.'; Pause-Menu; break }
            if (-not $config.Target) { Write-Fail 'No target configured. Choose option 8.'; Pause-Menu; break }
            $name = Read-Host 'File name in the remote workspace'
            $destination = Read-Host "Save to folder [$HOME\Downloads]"
            if (-not $destination) { $destination = Join-Path $HOME 'Downloads' }
            if ($name) {
                if (-not (Test-Path -LiteralPath $destination)) {
                    New-Item -ItemType Directory -Path $destination -Force | Out-Null
                }
                $remote = '{0}:C:/Users/{1}/workspace/{2}' -f $config.Alias, $config.User, $name
                & $scp $remote $destination
            }
            Pause-Menu
        }
        '6' {
            Invoke-MenuScript 'Show-PublicKey.ps1'
            Pause-Menu
        }
        '7' {
            Invoke-MenuScript 'Repair-KeyPermissions.ps1'
            Pause-Menu
        }
        '8' {
            Invoke-MenuScript 'Setup-Client.ps1'
            $config = Get-ClientConfig
            Pause-Menu
        }
        '0' {
            $running = $false
        }
        default {
            Write-Warn 'Choose a number from the menu.'
        }
    }
}
