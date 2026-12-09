<p align="center">
  <img src="assets/logo.svg" width="120" alt="Workstation Local logo">
</p>

<h1 align="center">Workstation Local</h1>

<p align="center">
  <strong>A private PC-to-PC remote workspace on your own LAN.</strong><br>
  SSH · key-only · no cloud · no port forwarding
</p>

<p align="center">
  <img alt="Platform: Windows 10 and 11" src="https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078D4?style=flat-square">
  <img alt="PowerShell 5.1" src="https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat-square">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-2DD4BF?style=flat-square"></a>
</p>

![Workstation Local banner](assets/banner.png)

## What it is

Workstation Local turns two Windows PCs on the same network into a small
remote-work pair. The **host** runs OpenSSH Server and a dedicated standard
account. The **client** connects with its own private key. There is no cloud
service, no relay, no router change, and no port forwarding.

Use it to:

- Run commands on a headless home PC from your laptop.
- Give an AI agent a constrained shell on another machine.
- Copy files into a workspace without exposing the rest of the host.
- Keep a backup workstation reachable from the local network.

![How Workstation Local works](assets/how-it-works.png)

## Quick start

You need administrator rights on both PCs. The whole flow takes about five
minutes plus one file handoff.

### 1. Set up the host PC

1. Copy the **`Host`** folder (or the whole repository) to the host.
2. Double-click **`Host\1-Setup-Host.cmd`** and approve the UAC prompt.
   It installs OpenSSH Server, starts `sshd`, creates the standard user
   `aiagent`, and allows TCP 22 from `LocalSubnet` only.
3. Double-click **`Host\4-Show-Host-Info.cmd`** and note the **Primary IPv4**
   address. It also writes `HOST-INFO.txt` to
   `Desktop\Workstation-Local-Exchange` (or a timestamped variant if antivirus
   blocks the normal name).

### 2. Set up the client PC

1. Copy the **`Client`** folder to the client.
2. Double-click **`Client\1-Setup-Client.cmd`**, enter the host address, and
   let it create this PC's SSH key.
3. It writes **`PAIR-REQUEST.txt`** to
   `Desktop\Workstation-Local-Exchange`. If a previous request is locked by
   antivirus, it writes a timestamped `PAIR-REQUEST-<time>.txt` instead. Move
   the newest file to the host.
4. On the host, double-click **`Host\2-Pair-Client.cmd`** and select the file.
5. Back on the client, double-click **`Client\2-Test-Connection.cmd`**.
   Every line should say **PASS**.
6. Open the menu with **`Client\3-Connect.cmd`**.

### 3. Lock it down

After the key login works, run **`Host\3-Harden-SSH.cmd`** on the host. It
disables password authentication, keeps public-key authentication, and adds
basic connection limits.

> **Why the file handoff?** Without a cloud broker, one small exchange is
> unavoidable. The pairing file contains a **public** key and the client
> computer name. The private key never leaves the client.

## What you get

| Client action | What it does |
|---|---|
| **1** Test the connection | Checks the address, TCP 22, SSH config, key login, and workspace |
| **2** Open an SSH shell | Interactive PowerShell on the host as `aiagent` |
| **3** Run a remote command | Runs one command and prints the result |
| **4** Copy a file to the host | Uploads to `C:\Users\aiagent\workspace` |
| **5** Copy a file from the host | Downloads from that workspace |
| **6** Show this PC's public key | Recreates a pairing request if needed |
| **7** Repair key permissions | Fixes the usual "unprotected private key" error |
| **8** Change target / re-run setup | Updates the host address or alias |

The client setup writes a managed block to `%USERPROFILE%\.ssh\config`, so
normal OpenSSH tools work too:

```powershell
ssh workstation-local "hostname; whoami"
scp .\report.txt workstation-local:C:/Users/aiagent/workspace/
scp workstation-local:C:/Users/aiagent/workspace/report.txt .\
```

## Security at a glance

![Workstation Local security model](assets/security-model.png)

- **Standard user:** `aiagent` is not an administrator. It cannot change
  services, firewall rules, or installed software.
- **Key-only SSH:** each client generates an Ed25519 key. After
  `3-Harden-SSH.cmd`, password login is disabled.
- **Local network only:** the firewall rule allows TCP 22 from `LocalSubnet`
  only. Nothing is exposed to the internet.
- **No cloud dependency:** no account, no relay, no third-party agent.
- **Private key stays local:** the key lives on the client with a restricted
  ACL. Only the public key is copied to the host.

Read [`docs/security.md`](docs/security.md) for the threat model, revocation
steps, and the full hardening checklist.

## Requirements

| Item | Requirement |
|---|---|
| Operating system | Windows 10 or 11 on both PCs. Windows 11 is recommended; Windows 10 is end-of-support. |
| PowerShell | Windows PowerShell 5.1 (built in) |
| Host features | OpenSSH Server (the setup installs it if missing) |
| Client features | OpenSSH Client (the setup installs it if missing) |
| Permissions | Administrator on each PC for the one-time setup |
| Network | Same LAN/subnet, or a routed private network that includes both PCs |
| Host address | Stable IPv4 address; a DHCP reservation is recommended |

No domain, cloud account, router login, or port forwarding is required.

## How it works

1. **Host setup** installs OpenSSH Server, sets it to start automatically,
   creates `aiagent`, gives it a workspace and logs folder, adds the
   `Workstation Local SSH` firewall rule for `LocalSubnet`, and writes host
   information to the desktop exchange folder.
2. **Client setup** creates an Ed25519 key, writes the `workstation-local`
   SSH alias, and produces a pairing request containing only the public key.
3. **Pairing** appends that public key to
   `C:\Users\aiagent\.ssh\authorized_keys`.
4. **Testing** checks TCP 22, the SSH config, key login, and the remote
   workspace before you rely on it.
5. **Daily use** is plain `ssh` and `scp`, or the menu.
6. **Hardening** turns off password authentication and applies basic limits.

See [`docs/architecture.md`](docs/architecture.md) for the component map and
sequence diagram.

## Repository layout

```text
Workstation-Local/
  Host/
    1-Setup-Host.cmd          install and configure the host
    2-Pair-Client.cmd         authorize a client public key
    3-Harden-SSH.cmd          disable password authentication
    4-Show-Host-Info.cmd      print/write the host address
    5-Test-Host.cmd           host readiness checks
    scripts/                  PowerShell implementation
  Client/
    1-Setup-Client.cmd        create key, alias, and pairing request
    2-Test-Connection.cmd     end-to-end link test
    3-Connect.cmd             interactive menu
    scripts/                  PowerShell implementation
  assets/                     logo, banner, diagrams
  docs/                       architecture, security, troubleshooting
  .github/                    issue templates and validation workflow
  LICENSE                     MIT
```

## FAQ

**Does it need the internet?**
Only to download the repository and, if Windows is missing OpenSSH, to install
the optional feature. Daily use is entirely local.

**Can I use it over the internet?**
Not as shipped. The firewall scope is `LocalSubnet`, and no port forwarding is
configured. If you need remote access, put both PCs on a VPN you trust. That is
a separate design decision.

**Is it one click?**
It is two one-time setups and one small file handoff. Windows requires a UAC
approval on each PC, and the pairing file replaces a cloud login.

**Does it provide a graphical desktop?**
No. This is SSH: a shell, commands, and file transfer. It does not use RDP.

**Can I connect more than one client?**
Yes. Run `Client\1-Setup-Client.cmd` on each client, then
`Host\2-Pair-Client.cmd` with each request file. Each client gets its own key.

**What if the host IP changes?**
Run `Host\4-Show-Host-Info.cmd` for the new address, then choose menu option
**8** on the client or run `1-Setup-Client.cmd -Target <address>`.

**How do I remove a client?**
Delete its line from `C:\Users\aiagent\.ssh\authorized_keys` on the host.
See [`docs/security.md`](docs/security.md#revoking-a-client).

**My antivirus blocks the pairing file.**
The client writes a fresh timestamped file when it cannot overwrite the old
one. If every write is blocked, allow
`Desktop\Workstation-Local-Exchange` in your antivirus, or run the setup from a
folder it allows. The pairing file contains only a public key.

**Can I change the username, port, or workspace?**
Yes, but it means editing both kits consistently. See
[`docs/customize.md`](docs/customize.md).

**Is it safe on a shared network?**
It is safer than opening RDP, but a LAN is still a trust boundary. Use the
hardening step, keep Windows patched, use disk encryption on the client, and
review `authorized_keys` regularly. Read [`docs/security.md`](docs/security.md).

## Troubleshooting

Start with [`docs/troubleshooting.md`](docs/troubleshooting.md). The most common
issues are a changed host IP, a firewall profile mismatch, or an unpaired key.

## Contributing

Issues and pull requests are welcome. Please read
[`CONTRIBUTING.md`](CONTRIBUTING.md) first. For security reports, use the
process in [`SECURITY.md`](SECURITY.md), not a public issue.

## License

MIT. See [`LICENSE`](LICENSE).
