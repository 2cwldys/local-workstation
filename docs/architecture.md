# Architecture

## Purpose

Workstation Local gives a client PC a shell and file-transfer path to a Windows
PC (`host`) over a trusted local network. The client can run Windows or Linux.
It is deliberately small: OpenSSH, one standard local account, one inbound
port, and no cloud component.

The host is Windows-only. The Linux client is a barebones Bash layer over the
same OpenSSH protocol; it does not configure or harden the host. The project is
local-only by design and is not intended for internet exposure.

## Component map

```text
Client PC                                      Host PC
+---------------------------+                  +------------------------------+
| Client\1-Setup-Client.cmd |                  | Host\1-Setup-Host.cmd        |
|   -> Setup-Client.ps1     |                  |   -> Setup-Host.ps1          |
|      - key generation     |                  |      - OpenSSH Server        |
|      - SSH config         |                  |      - sshd service          |
|      - pairing request    |                  |      - aiagent account       |
|                           |   TCP 22 / SSH   |      - firewall rule         |
| Client\2-Test-Connection  | <==============> |      - workspace/logs        |
| Client\3-Connect.cmd      |   key-only       |                              |
|   -> ssh / scp            |                  | Host\2-Pair-Client.cmd       |
+---------------------------+                  |   -> authorized_keys        |
                                               | Host\3-Harden-SSH.cmd        |
                                               | Host\4-Show-Host-Info.cmd    |
                                               | Host\5-Test-Host.cmd         |
                                               +------------------------------+
```

A Linux client replaces the PowerShell client pieces with
`Client/unix/setup.sh`, `test.sh`, and `connect.sh`. The host pieces and the
SSH protocol are unchanged.

The desktop folder `Workstation-Local-Exchange` is the handoff point for the
pairing request and host information. The Linux client uses
`~/Workstation-Local-Exchange` instead. Neither is a network share by default;
move the file however you prefer (USB, an existing share, or a chat message).
Only public keys and addresses belong in it.

## Host pieces

| Piece | Detail |
|---|---|
| `OpenSSH.Server` capability | Installed by `Setup-Host.ps1` if missing |
| `sshd` service | Set to Automatic and started immediately |
| Default shell | Windows PowerShell 5.1 |
| Agent account | Local standard user `aiagent`, random password, password never expires |
| Agent home | `C:\Users\aiagent` |
| Workspace | `C:\Users\aiagent\workspace` |
| Logs | `C:\Users\aiagent\logs` |
| Authorized keys | `C:\Users\aiagent\.ssh\authorized_keys` |
| Firewall rule | `Workstation Local SSH`: TCP 22 inbound, `LocalSubnet` only, all profiles |
| SSH config | `C:\ProgramData\ssh\sshd_config` |
| Host info | `Desktop\Workstation-Local-Exchange\HOST-INFO.txt` (timestamped fallback) |
| Reports | `C:\ProgramData\WorkstationLocal\host-report-*.txt` |

`Setup-Host.ps1` disables the broad built-in OpenSSH firewall rules and adds
the scoped rule. It also grants the agent account full control of its own
`.ssh` directory and key file, while keeping SYSTEM and Administrators access.

## Client pieces

### Windows client

| Piece | Detail |
|---|---|
| Private key | `%USERPROFILE%\.ssh\workstation_local_agent` |
| Public key | Same path with `.pub` |
| SSH config | Managed block in `%USERPROFILE%\.ssh\config` |
| Alias | `workstation-local` |
| Saved state | `%APPDATA%\WorkstationLocal\config.json` |
| Pairing request | `Desktop\Workstation-Local-Exchange\PAIR-REQUEST.txt` (timestamped fallback) |

### Linux client

| Piece | Detail |
|---|---|
| Private key | `~/.ssh/workstation_local_agent` |
| Public key | Same path with `.pub` |
| SSH config | Managed block in `~/.ssh/config` |
| Alias | `workstation-local` |
| Saved state | `~/.config/workstation-local/alias` |
| Pairing request | `~/Workstation-Local-Exchange/PAIR-REQUEST.txt` |

The managed block is delimited by `# >>> Workstation Local >>>` and
`# <<< Workstation Local <<<`. Re-running setup replaces only that block and
backs up the previous config first. Both clients generate their own key; the
pairing request contains only the public key.

## Setup sequence

```mermaid
sequenceDiagram
    autonumber
    actor Admin
    participant Client
    participant Host

    Admin->>Host: Host\1-Setup-Host.cmd
    Host->>Host: Install OpenSSH Server, start sshd
    Host->>Host: Create aiagent (standard user)
    Host->>Host: Add LocalSubnet firewall rule
    Host-->>Admin: Print address + HOST-INFO.txt

    Admin->>Client: Client\1-Setup-Client.cmd (or Client/unix/setup.sh)
    Client->>Client: Generate Ed25519 key
    Client->>Client: Write workstation-local SSH block
    Client-->>Admin: PAIR-REQUEST (public key)

    Admin->>Host: Host\2-Pair-Client.cmd
    Host->>Host: Append key to authorized_keys

    Admin->>Client: Client\2-Test-Connection.cmd
    Client->>Host: TCP 22 + SSH login
    Host-->>Client: hostname + whoami
    Client-->>Admin: PASS / FAIL report

    Admin->>Host: Host\3-Harden-SSH.cmd
    Host->>Host: PasswordAuthentication no, restart sshd
```

## Runtime flow

1. The client resolves the `workstation-local` alias from its SSH config.
2. It opens TCP 22 to the host address.
3. Windows Firewall evaluates the `Workstation Local SSH` rule and the
   `LocalSubnet` scope. This is the local-only boundary.
4. `sshd` accepts the connection and offers public-key authentication.
5. The client signs the challenge with its private key.
6. `sshd` checks `C:\Users\aiagent\.ssh\authorized_keys`.
7. A PowerShell session starts as `aiagent`.
8. The client runs a command, opens a shell, or copies a file with `scp`.

Only TCP 22 is required inbound. No outbound service, broker, or account is
used. The firewall scope is the local subnet; do not add a router port
forward.

## Design decisions

### Local-only scope

The firewall rule is scoped to `LocalSubnet`, and the setup does not create a
router port forward. The intended use is a trusted home or office LAN, not the
public internet. A VPN can extend the network if the operator understands that
separate trust boundary, but internet exposure is outside this design.

### Windows host, Windows or Linux client

The host pieces depend on Windows OpenSSH Server, Windows accounts, Windows
Firewall, and `C:\ProgramData\ssh`, so the host remains Windows-only. The
client is just an OpenSSH peer: Windows gets a PowerShell kit, and Linux gets a
small Bash kit with the same key and config conventions. macOS usually works
with the Bash kit but is not the tested target.

### SSH instead of RDP

OpenSSH Server is available on Windows 10 and 11, including Home editions. RDP
hosting is not available on Windows 10 Home, and a shell is a smaller surface
than a full desktop. The tradeoff is no graphical session.

### Standard user instead of administrator

`aiagent` can read and write its own profile and workspace, run programs in its
session, and inspect what a normal user can inspect. It cannot change services,
firewall rules, SSH configuration, or installed software. This limits the
blast radius of a mistaken command or a compromised client key.

### Key-only authentication

Passwords are guessable, reused, and phishable. The client generates an
Ed25519 key; the private half never leaves the client. `3-Harden-SSH.cmd`
disables password authentication after the key path is proven.

### LocalSubnet firewall scope

The rule allows TCP 22 from the local subnet only. There is no router port
forward and no public listener. This keeps the host unreachable from the
internet even if the router's default configuration changes.

### Manual pairing

There is no cloud broker and no automatic trust-on-first-use. The client
generates the key and the pairing request automatically, but a human moves the
request to the host and approves it. The host can accept the request file or a
direct `-PublicKey` line. Either way, the exchanged material is a public key,
not a secret. The approval step is the trust boundary.

## Failure handling

| Failure | Effect | Recovery |
|---|---|---|
| Host IP changes | Client cannot connect | Run `Host\4-Show-Host-Info.cmd`, update the client target |
| `sshd` stops | Connection refused | `Start-Service sshd`; rerun host setup if needed |
| Firewall rule missing | Timeout | Rerun `Host\1-Setup-Host.cmd` |
| Key removed | `Permission denied (publickey)` | Pair the client again |
| Config block removed | Alias unknown | Rerun `Client\1-Setup-Client.cmd` or `Client/unix/setup.sh` |
| Linux key permissions too open | `UNPROTECTED PRIVATE KEY FILE` | `chmod 600 ~/.ssh/workstation_local_agent` |
| Host key changed | SSH warns about identification | Verify the host, then `ssh-keygen -R <address>` |
| Agent account locked | Login fails | `Unlock-LocalUser -Name aiagent` as admin |

## Extending

- **More clients:** repeat the client setup and pairing for each PC, Windows or
  Linux. Every client gets a separate key line.
- **A different port:** change `Port` in `sshd_config`, the firewall rule, and
  the client config together. See [`customize.md`](customize.md).
- **A narrower scope:** replace `LocalSubnet` with a specific CIDR, for example
  `192.168.1.0/24`.
- **A privileged task:** do not promote `aiagent`. Create a narrowly scoped
  scheduled task or a separate admin-approved workflow instead.

## Related documents

- [Security model](security.md)
- [Troubleshooting](troubleshooting.md)
- [Customization](customize.md)
- [Publishing](publishing.md)
