# Security model

## Scope

Local Workstation is a **local-only** tool for a trusted home or office LAN. It
is not designed for internet exposure, multi-tenant hosting, or an untrusted
network. The default firewall rule is scoped to `LocalSubnet`, and no router
port forwarding is created. If you extend the network with a VPN, treat that
VPN as a separate trust boundary and review it before relying on it.

The host is Windows-only. The client can be Windows or Linux; the same key and
host-authorization rules apply to both.

## Assets

| Asset | Where it lives | Why it matters |
|---|---|---|
| Host data | Host disks and user profiles | The agent can read what a standard user can read |
| Windows client private key | `%USERPROFILE%\.ssh\local_workstation_agent` | Anyone with it can log in as `aiagent` until revoked |
| Linux client private key | `~/.ssh/local_workstation_agent` | Anyone with it can log in as `aiagent` until revoked |
| Host public key | `C:\Users\aiagent\.ssh\authorized_keys` | Defines which clients are trusted |
| `aiagent` password | Local SAM database | Used for local console logon; SSH uses the key |
| SSH configuration | `C:\ProgramData\ssh\sshd_config` | Controls authentication and session behavior |

The private key never leaves the client. The pairing file contains only the
public key and the client computer name.

## Trust boundaries

```text
[ client PC ] -- TCP 22 / SSH / key-only --> [ LocalSubnet firewall ] --> [ sshd ] --> [ aiagent ]
```

- The **client** (Windows or Linux) is trusted to hold a private key and run
  commands as `aiagent`.
- The **LAN** is trusted for transport availability, but SSH protects the
  contents of the connection. A hostile LAN can still block, redirect, or
  observe metadata. Do not expose the host to the internet.
- The **host** is trusted to enforce Windows account and file permissions.
- The **agent account** is not trusted with administrator rights.

## Threats and mitigations

| Threat | Mitigation | Residual risk |
|---|---|---|
| Internet scanning or exploitation | No port forwarding; firewall allows `LocalSubnet` only | A router misconfiguration or a flat public network could expose port 22 |
| Password guessing | Key-only SSH after hardening; `MaxAuthTries 3` | Password auth is available until `3-Harden-SSH.cmd` runs |
| Credential stuffing | No password is accepted over SSH after hardening | The local Windows password still exists for console logon |
| Lateral movement from the host | `aiagent` is a standard user; no service, firewall, or install rights | It can read files that standard users can read and run normal user programs |
| Stolen client key | Restricted key permissions, disk encryption, revocation, separate key per client | The thief has access until the key is removed |
| Linux client key readable by other users | `umask 077`, `chmod 600`, and disk encryption | A root compromise or a copied backup defeats this |
| Malicious or mistaken agent | Workspace-only default; no admin rights; explicit approval for privileged tasks | It can consume CPU/disk and run any program available to a standard user |
| Network eavesdropping | SSH encrypts the session | Traffic analysis, DNS, and ARP metadata remain visible |
| Host-key substitution | `StrictHostKeyChecking accept-new`; verify the fingerprint out of band for high-assurance setups | First connection is trust-on-first-use |
| Physical access | BitLocker, Windows password, locked screen | DMA, evil-maid, or an unlocked session defeat this |
| Supply-chain tampering | Small, readable scripts; no third-party binaries | Review the code and pin a commit if you need reproducibility |
| Unpatched Windows | Windows Update; migrate off Windows 10 | Windows 10 is end-of-support |

## Hardening checklist

- [ ] Run `Host\3-Harden-SSH.cmd` after the first successful key login.
- [ ] Confirm `PasswordAuthentication no` and `PubkeyAuthentication yes`.
- [ ] Confirm `aiagent` is not in the Administrators group.
- [ ] Confirm the firewall rule is limited to `LocalSubnet`, not `Any`.
- [ ] Confirm the built-in broad OpenSSH firewall rules are disabled.
- [ ] Do not create a router port-forward for TCP 22.
- [ ] Enable BitLocker on a Windows client and, if possible, the host.
- [ ] Enable disk encryption on a Linux client.
- [ ] Confirm the Linux key is `600` and `~/.ssh` is not world-readable.
- [ ] Keep the host and client operating systems and OpenSSH updated.
- [ ] Remove unused keys from `authorized_keys`.
- [ ] Use a DHCP reservation so the host address is stable.
- [ ] Run the client as your normal account; do not run it elevated.
- [ ] Protect the client with a screen lock and a strong password.
- [ ] Review host logs after the first week of use.

## Verify the configuration

Run these on the host in an elevated PowerShell window:

```powershell
Get-Service sshd | Format-List Name, Status, StartType
Get-NetTCPConnection -LocalPort 22 -State Listen
Get-NetFirewallRule -DisplayName 'Local Workstation SSH' |
    Format-List DisplayName, Enabled, Profile, Direction, Action
Get-NetFirewallAddressFilter -AssociatedNetFirewallRule (
    Get-NetFirewallRule -DisplayName 'Local Workstation SSH'
) | Format-List RemoteAddress
Get-LocalUser -Name aiagent | Format-List Name, Enabled, PasswordLastSet
Get-LocalGroupMember -Group Administrators
Get-Content C:\ProgramData\ssh\sshd_config |
    Select-String '^(PubkeyAuthentication|PasswordAuthentication|KbdInteractiveAuthentication|PermitEmptyPasswords|MaxAuthTries|ClientAliveInterval|ClientAliveCountMax)'
```

Expected highlights:

```text
PasswordAuthentication no
PubkeyAuthentication yes
KbdInteractiveAuthentication no
PermitEmptyPasswords no
MaxAuthTries 3
```

From the client, a non-interactive login proves the key path:

```powershell
ssh -o BatchMode=yes local-workstation "hostname; whoami"
```

It should print the host name and `host\aiagent` without any prompt. The same
command works on Linux, where the alias lives in `~/.ssh/config`. On Linux,
also confirm the key is not group- or world-readable:

```bash
stat -c '%a %n' ~/.ssh/local_workstation_agent
```

The expected mode is `600`.

## Revoking a client

1. List the authorized keys with fingerprints:

   ```powershell
   $keyFile = 'C:\Users\aiagent\.ssh\authorized_keys'
   $tmp = Join-Path $env:TEMP 'authorized_keys.list'
   Get-Content $keyFile |
       Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') } |
       Set-Content $tmp
   ssh-keygen -lf $tmp
   Remove-Item $tmp
   ```

2. Back up the file and edit it:

   ```powershell
   Copy-Item $keyFile "$keyFile.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
   notepad $keyFile
   ```

3. Delete the line for the revoked client, save, and test a new login with a
   different client. Existing sessions stay open until they exit; new logins
   fail immediately. Restarting `sshd` is not required for an
   `authorized_keys` change.

4. Delete the private key from the revoked client.

   Windows:

   ```powershell
   Remove-Item "$HOME\.ssh\local_workstation_agent" -Force
   Remove-Item "$HOME\.ssh\local_workstation_agent.pub" -Force
   ```

   Linux:

   ```bash
   rm -f ~/.ssh/local_workstation_agent ~/.ssh/local_workstation_agent.pub
   ```

## Key rotation

1. Leave the old key in place until the new one works.
2. On the client, rename or delete the key, then re-run the client setup with
   the same target. It generates a new key. Windows uses
   `Client\1-Setup-Client.cmd`; Linux uses `Client/unix/setup.sh`.
3. Pair the new public key on the host with `Host\2-Pair-Client.cmd`, using
   the request file or `-PublicKey`.
4. Run the client test; every check must pass. Windows uses
   `Client\2-Test-Connection.cmd`; Linux uses `Client/unix/test.sh`.
5. Remove the old key line from `authorized_keys`.

Each client should have its own key. Do not copy a private key between PCs.

## Logging and audit

On the host:

```powershell
Get-WinEvent -LogName 'OpenSSH/Operational' -MaxEvents 50
```

If file logging is enabled, also check
`C:\ProgramData\ssh\logs\sshd.log`.

On the client, use verbose SSH for a failed login:

```powershell
ssh -vvv local-workstation "hostname"
```

Logs and screenshots can contain host names, IP addresses, and public keys.
Redact them before posting a public issue.

## Limitations

- No multi-factor authentication.
- No per-command allowlist. A standard user can run any program it can access.
- No session recording or file-integrity monitoring.
- No protection if either endpoint is already compromised.
- No graphical desktop. This is not RDP.
- No support for an untrusted LAN. SSH encrypts traffic, but a hostile network
  can still disrupt or observe metadata.
- No automatic key expiry. Revocation is manual.
- No automatic key distribution. The client generates the key and request, but
  a human must approve the public key on the host. That is the trust boundary.
- The Linux client is barebones and does not configure or harden the host.
- macOS is not a tested client target.
- Windows 10 is end-of-support. Prefer Windows 11.

If the host stores data that `aiagent` must not read, fix the NTFS permissions
on those folders. The account boundary only helps if the file permissions are
correct.

## Reporting

See [`../SECURITY.md`](../SECURITY.md). Do not include private keys, passwords,
or unredacted logs in a public issue.
