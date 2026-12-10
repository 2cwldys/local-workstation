# Troubleshooting

## First, check the two ends

On a **Windows client**:

```powershell
Test-NetConnection <host-address> -Port 22
ssh -vvv workstation-local "hostname"
```

On a **Linux client**, the Bash test does the same checks:

```bash
./Client/unix/test.sh
ssh -vvv workstation-local "hostname"
```

`TcpTestSucceeded : True` (or a passing TCP check) means the network path and
listener are working. If it fails, fix the host or the network before changing
SSH keys.

On the **host**, in an elevated PowerShell window:

```powershell
Get-Service sshd
Get-NetTCPConnection -LocalPort 22 -State Listen
Get-NetFirewallRule -DisplayName 'Workstation Local SSH' |
    Format-List DisplayName, Enabled, Profile, Direction, Action
Get-NetFirewallAddressFilter -AssociatedNetFirewallRule (
    Get-NetFirewallRule -DisplayName 'Workstation Local SSH'
) | Format-List RemoteAddress
```

## Common problems

| Symptom | Likely cause | Fix |
|---|---|---|
| `Connection refused` | `sshd` is stopped, or the port is wrong | `Start-Service sshd`; check the `Port` in `sshd_config` |
| `Connection timed out` | Wrong address, firewall, or a different subnet | Run `Test-NetConnection`; confirm both PCs are on the same subnet; check the rule's `RemoteAddress` |
| `Permission denied (publickey)` | Key not paired, wrong user, or wrong key file | Re-run `Host\2-Pair-Client.cmd`; inspect `authorized_keys`; run `ssh -vvv` |
| `UNPROTECTED PRIVATE KEY FILE` | The key is readable by other accounts | Windows: client menu **7**, or `icacls` on the key. Linux: `chmod 600 ~/.ssh/workstation_local_agent` |
| `Bad owner or permissions on ~/.ssh/config` | Linux SSH config is group- or world-writable | `chmod 600 ~/.ssh/config` |
| `Host key verification failed` | The host was reinstalled or its host key changed | Verify the host, then `ssh-keygen -R <host-address>` and reconnect |
| `Could not resolve hostname workstation-local` | The managed SSH block is missing | Re-run `Client\1-Setup-Client.cmd` or `Client/unix/setup.sh` |
| `The term 'ssh' is not recognized` | Windows OpenSSH Client is missing | Install **OpenSSH Client** in Optional Features, then reopen the terminal |
| `ssh-keygen: command not found` | Linux OpenSSH client package is incomplete | Install the OpenSSH client package for your distribution |
| `bash: /usr/bin/env: 'bash\r'` | The Linux scripts were checked out with Windows CRLF | Run `sed -i 's/\r$//' Client/unix/*.sh` or re-checkout with LF |
| `scp: dest open ... Permission denied` | Wrong remote path or workspace ACL | Use `C:/Users/aiagent/workspace/` and confirm the folder exists |
| UAC prompt never appears | The `.cmd` was not started as administrator | Right-click the `.cmd` and choose **Run as administrator** |
| `aiagent` is locked out | Too many failed local logons | As admin: `Unlock-LocalUser -Name aiagent` |
| Password login still works | Hardening did not apply, or a later directive overrides it | Run `Host\3-Harden-SSH.cmd`; check the effective config |
| `sshd` will not start | Config error, port conflict, or host-key permissions | Run `sshd -t`; check port 22; read the OpenSSH event log |
| Firewall rule is missing | Host setup did not complete | Re-run `Host\1-Setup-Host.cmd` |
| Host address changed | DHCP assigned a new address | Run `Host\4-Show-Host-Info.cmd`; update the client via menu **8** |
| Pairing says “no valid key” | The file contains a fingerprint, not a public key | Use the full line starting with `ssh-ed25519` |
| Pairing says the agent account is missing | Host setup was not run | Run `Host\1-Setup-Host.cmd` first |
| Pairing file cannot be written | Antivirus ransomware protection is blocking the Desktop folder | Use the timestamped `PAIR-REQUEST-<time>.txt` the client creates, allow the folder in the antivirus, or copy the public key manually |

## Fix key permissions on the client

The setup normally does this for you. If SSH still complains:

```powershell
$key = "$HOME\.ssh\workstation_local_agent"
icacls $key /inheritance:r /grant:r "$($env:USERDOMAIN)\$($env:USERNAME):(F)" "SYSTEM:(F)" "BUILTIN\Administrators:(F)"
```

Then verify:

```powershell
icacls $key
```

On Linux:

```bash
chmod 700 ~/.ssh
chmod 600 ~/.ssh/config ~/.ssh/workstation_local_agent
chmod 644 ~/.ssh/workstation_local_agent.pub
```

## Check the effective SSH server configuration

On the host:

```powershell
& "$env:SystemRoot\System32\OpenSSH\sshd.exe" -T |
    Select-String '^(pubkeyauthentication|passwordauthentication|kbdinteractiveauthentication|permitemptypasswords|maxauthtries|port)'
```

If `sshd -T` is unavailable on your build, read the file directly:

```powershell
Get-Content C:\ProgramData\ssh\sshd_config |
    Select-String '^(PubkeyAuthentication|PasswordAuthentication|KbdInteractiveAuthentication|PermitEmptyPasswords|MaxAuthTries|Port)'
```

Look for a later duplicate or a `Match` block that overrides an earlier value.
`3-Harden-SSH.cmd` writes its settings before the first `Match` block and
validates the file before restarting.

## Recover from a changed host key

Only do this after confirming the host is the machine you expect. A changed
host key can mean a rebuild, or it can mean an impersonation attempt.

```powershell
ssh-keygen -R <host-address>
ssh workstation-local "hostname"
```

Compare the new fingerprint with the host's key:

```powershell
# On the host, as administrator
ssh-keygen -lf C:\ProgramData\ssh\ssh_host_ed25519_key.pub
```

## Read the logs

Host:

```powershell
Get-WinEvent -LogName 'OpenSSH/Operational' -MaxEvents 50
```

If file logging is enabled, also check
`C:\ProgramData\ssh\logs\sshd.log`.

Client:

```powershell
ssh -vvv workstation-local "hostname"
```

Verbose output shows which key was offered and why authentication failed. It
can also contain your user name and paths; redact it before sharing.

## Reset the client link

1. Run `Client\3-Connect.cmd` and choose **8** to change the target.
2. If the alias is missing, re-run `Client\1-Setup-Client.cmd`.
3. To start over with a new key, remove the key and re-run setup:

   ```powershell
   Remove-Item "$HOME\.ssh\workstation_local_agent" -Force
   Remove-Item "$HOME\.ssh\workstation_local_agent.pub" -Force
   ```

   Then pair the new public key on the host.

On Linux, re-run `Client/unix/setup.sh --host <address>` to repair the config,
or remove the key and run it again to generate a new one:

```bash
rm -f ~/.ssh/workstation_local_agent ~/.ssh/workstation_local_agent.pub
./Client/unix/setup.sh --host <address>
```

## Reset the host setup

`Host\1-Setup-Host.cmd` is safe to re-run. It does not remove existing
authorized keys or the agent account. It recreates missing folders and the
firewall rule, and it restarts `sshd`.

If you need a clean removal, see
[Uninstall](customize.md#uninstall) in the customization guide.

## Before asking for help

Collect, then redact:

- Windows version and build on the host, and the client OS and version.
- The output of `Test-NetConnection <host> -Port 22`, or
  `./Client/unix/test.sh` on Linux.
- The output of `ssh -vvv workstation-local "hostname"` (remove user names and
  paths if you prefer).
- `Get-Service sshd` and the firewall rule output.
- The exact error text.

Never post a private key, a password, or an unredacted `authorized_keys` file.
Public keys are not secret, but they identify clients.
