<p align="center">
  <img src="assets/logo.svg" width="120" alt="Local Workstation logo">
</p>

<h1 align="center">Local Workstation</h1>

<p align="center">
  <strong>Turn an older Windows PC into a private agent workstation on your LAN.</strong><br>
  SSH · key-only · no cloud · no port forwarding
</p>

<p align="center">
  <img alt="Host: Windows 10 and 11" src="https://img.shields.io/badge/host-Windows%2010%20%7C%2011-0078D4?style=flat-square">
  <img alt="Client: Windows and Linux" src="https://img.shields.io/badge/client-Windows%20%7C%20Linux-2DD4BF?style=flat-square">
  <img alt="Scope: local network only" src="https://img.shields.io/badge/scope-local%20network%20only-F59E0B?style=flat-square">
  <img alt="PowerShell 5.1" src="https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat-square">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-2DD4BF?style=flat-square"></a>
</p>

![Local Workstation banner](assets/banner.png)

> **Local use only.** This project is for a trusted home or office LAN. It is
> not a remote-access service and must not be exposed to the internet. The
> host firewall is scoped to `LocalSubnet`, and no router port forwarding is
> configured.

## What it is

Local Workstation turns an older Windows PC into a private shell and file
workspace for a newer computer on the same LAN. The **host** runs OpenSSH
Server and a dedicated standard account. The **client** connects with its own
private key. The host must be Windows; the client can be Windows or Linux.
There is no cloud service, no relay, no router change, and no port forwarding.

It is a good fit when you want an AI agent (or a person) on a newer machine to
keep using an older PC as a real workstation, without giving that agent a
graphical desktop or an administrator account.

Use it to:

- Keep an older Windows PC useful as an agent workstation.
- Run commands on a headless home PC from your laptop.
- Give an AI agent a constrained shell on another machine.
- Copy files into a workspace without exposing the rest of the host.
- Keep a backup workstation reachable from the local network.

| Good fit | Not a fit |
|---|---|
| A trusted home or office LAN | Internet-facing remote access |
| A Windows host you control | An untrusted public network |
| Windows or Linux clients | A graphical desktop or RDP replacement |
| One or a few key-only clients | A multi-tenant server or cloud relay |

![How Local Workstation works](assets/how-it-works.png)

## Quick start

You need administrator rights on the Windows host and on a Windows client for
the one-time setup. A Linux client needs no administrator rights. The whole
flow takes about five minutes plus one file handoff.

### 1. Set up the host PC

1. Copy the **`Host`** folder (or the whole repository) to the host.
2. Double-click **`Host\1-Setup-Host.cmd`** and approve the UAC prompt.
   It installs OpenSSH Server, starts `sshd`, creates the standard user
   `aiagent`, and allows TCP 22 from `LocalSubnet` only.
3. Double-click **`Host\4-Show-Host-Info.cmd`** and note the **Primary IPv4**
   address. It also writes `HOST-INFO.txt` to
   `Desktop\Local-Workstation-Exchange` (or a timestamped variant if antivirus
   blocks the normal name).

### 2. Set up a Windows client

1. Copy the **`Client`** folder to the client.
2. Double-click **`Client\1-Setup-Client.cmd`**, enter the host address, and
   let it create this PC's SSH key. The key is generated locally.
3. It writes **`PAIR-REQUEST.txt`** to
   `Desktop\Local-Workstation-Exchange`. If a previous request is locked by
   antivirus, it writes a timestamped `PAIR-REQUEST-<time>.txt` instead. Move
   the newest file to the host.
4. On the host, double-click **`Host\2-Pair-Client.cmd`** and select the file.
   If you already have the public key line, you can pass it directly instead:
   `Host\2-Pair-Client.cmd -PublicKey "ssh-ed25519 AAAA..."`
5. Back on the client, double-click **`Client\2-Test-Connection.cmd`**.
   Every line should say **PASS**.
6. Open the menu with **`Client\3-Connect.cmd`**.

### Alternative: Linux client

The host is still Windows. A Linux client with Bash and OpenSSH can use the
barebones client in `Client/unix`:

```bash
chmod +x Client/unix/*.sh
./Client/unix/setup.sh --host <host-address>
```

`setup.sh` generates the key, writes the SSH alias, and creates
`~/Local-Workstation-Exchange/PAIR-REQUEST.txt`. Copy that file to the host,
pair it with `Host\2-Pair-Client.cmd`, then run:

```bash
./Client/unix/test.sh
./Client/unix/connect.sh
```

macOS usually works with the same Bash scripts, but Linux is the tested
target. See [`Client/unix/README.md`](Client/unix/README.md).

### 3. Lock it down

After the key login works, run **`Host\3-Harden-SSH.cmd`** on the host. It
disables password authentication, keeps public-key authentication, and adds
basic connection limits.

> **How keys work:** the client generates its own Ed25519 key automatically.
> The pairing file contains only the **public** key and the client computer
> name; the private key never leaves the client. The file is not transmitted
> automatically: move it to the host and approve it. That manual approval is
> the trust boundary, so there is no cloud auto-enrollment.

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

The Windows client writes a managed block to `%USERPROFILE%\.ssh\config`; the
Linux client writes the same block to `~/.ssh/config`. Normal OpenSSH tools
work too:

```powershell
ssh local-workstation "hostname; whoami"
scp .\report.txt local-workstation:C:/Users/aiagent/workspace/
scp local-workstation:C:/Users/aiagent/workspace/report.txt .\
```

On Linux, use `Client/unix/connect.sh` for the menu, or the same `ssh` and
`scp` commands shown above.

## Security at a glance

![Local Workstation security model](assets/security-model.png)

- **Standard user:** `aiagent` is not an administrator. It cannot change
  services, firewall rules, or installed software.
- **Key-only SSH:** each client generates an Ed25519 key. After
  `3-Harden-SSH.cmd`, password login is disabled.
- **Local network only:** the firewall rule allows TCP 22 from `LocalSubnet`
  only. Nothing is exposed to the internet.
- **No cloud dependency:** no account, no relay, no third-party agent.
- **Private key stays local:** the key lives on the client with restricted
  permissions. Only the public key is copied to the host.

Read [`docs/security.md`](docs/security.md) for the threat model, revocation
steps, and the full hardening checklist.

## Requirements

| Item | Requirement |
|---|---|
| Host OS | Windows 10 or 11. Windows 11 is recommended; Windows 10 is end-of-support. |
| Client OS | Windows 10 or 11, or Linux with Bash 3.2+ and OpenSSH. macOS usually works with the Linux scripts but is not tested. |
| Host features | OpenSSH Server (the setup installs it if missing) |
| Windows client | OpenSSH Client (the setup installs it if missing), PowerShell 5.1 |
| Linux client | `bash`, `ssh`, `ssh-keygen`, and `scp` |
| Permissions | Administrator on the host and on a Windows client for setup; no admin needed on Linux |
| Network | Same trusted LAN/subnet, or a routed private network that includes both PCs |
| Host address | Stable IPv4 address; a DHCP reservation is recommended |

No domain, cloud account, router login, or port forwarding is required. Do not
expose TCP 22 to the internet.

## How it works

1. **Host setup** installs OpenSSH Server, sets it to start automatically,
   creates `aiagent`, gives it a workspace and logs folder, adds the
   `Local Workstation SSH` firewall rule for `LocalSubnet`, and writes host
   information to the desktop exchange folder.
2. **Client setup** (Windows or Linux) creates an Ed25519 key, writes the
   `local-workstation` SSH alias, and produces a pairing request containing
   only the public key.
3. **Pairing** appends that public key to
   `C:\Users\aiagent\.ssh\authorized_keys`. The host accepts a request file or
   a direct `-PublicKey` line.
4. **Testing** checks TCP 22, the SSH config, key login, and the remote
   workspace before you rely on it.
5. **Daily use** is plain `ssh` and `scp`, or the menu.
6. **Hardening** turns off password authentication and applies basic limits.

See [`docs/architecture.md`](docs/architecture.md) for the component map and
sequence diagram.

## Repository layout

```text
Local-Workstation/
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
    unix/                     barebones Linux client (Bash)
  assets/                     logo, banner, diagrams
  docs/                       architecture, security, troubleshooting
  .github/                    issue templates and validation workflow
  LICENSE                     MIT
```

## FAQ

**Does it generate keys automatically?**
Yes. Both client setups create a unique Ed25519 key on first run, write the
managed SSH config, and produce a pairing request containing only the public
key. The request is not sent anywhere; move it to the host and approve it. If
you already have the public key line, the host accepts it directly:
`Host\2-Pair-Client.cmd -PublicKey "ssh-ed25519 AAAA..."`.

**Does it need the internet?**
Only to download the repository and, if Windows is missing OpenSSH, to install
the optional feature. Daily use is entirely local.

**Is it self-contained?**
Yes for Windows use: PowerShell 5.1 and Windows OpenSSH, with no third-party
modules or cloud service. The Linux client needs only Bash and OpenSSH.

**Can I use it over the internet?**
No. This is a local-only design. The firewall scope is `LocalSubnet`, no port
forwarding is configured, and you should not expose TCP 22 to the internet. If
you need remote access, use a VPN you trust; that is outside this project's
scope.

**Does it work with Linux?**
The host is Windows-only. A Linux client can use the scripts in
`Client/unix`. macOS usually works with the same Bash scripts, but Linux is the
tested target.

**Is it only for old PCs?**
It works between any supported host and client, but it is designed for keeping
an older Windows machine useful as an agent workstation: shell access and file
transfer without a graphical desktop or administrator rights.

**Is it one click?**
It is two one-time setups and one small file handoff. Windows requires a UAC
approval on each PC, and the pairing file replaces a cloud login.

**Does it provide a graphical desktop?**
No. This is SSH: a shell, commands, and file transfer. It does not use RDP.

**Can I connect more than one client?**
Yes. Run the client setup on each PC, then `Host\2-Pair-Client.cmd` with each
request file or public key. Each client gets its own key.

**What if the host IP changes?**
Run `Host\4-Show-Host-Info.cmd` for the new address, then choose menu option
**8** on a Windows client or run `1-Setup-Client.cmd -Target <address>`. On
Linux, re-run `Client/unix/setup.sh --host <address>`.

**How do I remove a client?**
Delete its line from `C:\Users\aiagent\.ssh\authorized_keys` on the host.
See [`docs/security.md`](docs/security.md#revoking-a-client).

**My antivirus blocks the pairing file.**
On Windows, the client writes a fresh timestamped file when it cannot
overwrite the old one. If every write is blocked, allow
`Desktop\Local-Workstation-Exchange` in your antivirus, or run the setup from a
folder it allows. On Linux, the request is written to
`~/Local-Workstation-Exchange`. The pairing file contains only a public key.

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
