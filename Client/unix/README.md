# Linux client (barebones)

This is a small Bash client for a **Windows host** running Workstation Local.
It uses the same key-only SSH design as the Windows client, but it does not
configure the host. It is for a trusted local network only; do not expose the
host to the internet.

## Requirements

- Linux with Bash 3.2 or newer
- OpenSSH client: `ssh`, `ssh-keygen`, and `scp`
- Network access to the host on TCP 22

No PowerShell, Python, Node, or extra packages are required. macOS usually
works with the same commands if Bash and OpenSSH are installed, but Linux is
the tested target.

## Quick start

From the repository root:

```bash
chmod +x Client/unix/*.sh
./Client/unix/setup.sh --host 192.168.1.50
```

Replace the address with the host's IPv4 address from
`Host\4-Show-Host-Info.cmd`.

The setup:

- generates an Ed25519 key at `~/.ssh/workstation_local_agent`
- writes a managed `Host workstation-local` block to `~/.ssh/config`
- saves the alias in `~/.config/workstation-local/alias`
- writes `~/Workstation-Local-Exchange/PAIR-REQUEST.txt`

The key is generated locally. Only the **public** key goes into the pairing
request; the private key never leaves this computer.

Copy that pairing file to the Windows host, run `Host\2-Pair-Client.cmd` there,
and select it. If you already have the public key line, you can pass it
directly instead:

```powershell
Host\2-Pair-Client.cmd -PublicKey "ssh-ed25519 AAAA..."
```

Then:

```bash
./Client/unix/test.sh
./Client/unix/connect.sh
```

## Commands

| Command | What it does |
|---|---|
| `setup.sh --host <address>` | Create the key, SSH config, and pairing request |
| `test.sh` | Check config, key permissions, TCP 22, key login, and workspace |
| `connect.sh` | Menu: shell, command, copy, test, and show key |

Optional flags:

```bash
./Client/unix/setup.sh \
  --host 192.168.1.50 \
  --user aiagent \
  --port 22 \
  --alias workstation-local \
  --key ~/.ssh/workstation_local_agent
```

The alias is saved in `~/.config/workstation-local/alias`, so `test.sh` and
`connect.sh` use it automatically. You can override it with `--alias`.

## Daily use

```bash
ssh workstation-local "hostname; whoami"
scp ./report.txt workstation-local:C:/Users/aiagent/workspace/
scp workstation-local:C:/Users/aiagent/workspace/report.txt ./
```

## Pairing

The pairing file contains only:

- the client computer name
- the host address and user
- your **public** key

The private key stays at `~/.ssh/workstation_local_agent` with mode `600`.
The host pairing script also accepts a text file containing only the
`ssh-ed25519 ...` line.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Permission denied (publickey)` | Run `Host\2-Pair-Client.cmd` on the host with the pairing file |
| `Bad owner or permissions on ~/.ssh/config` | `chmod 600 ~/.ssh/config` |
| `WARNING: UNPROTECTED PRIVATE KEY FILE` | `chmod 600 ~/.ssh/workstation_local_agent` |
| `bash: /usr/bin/env: 'bash\r'` | The script has Windows CRLF; on Linux run `sed -i 's/\r$//' Client/unix/*.sh` (on macOS use `sed -i ''`) |
| `Host workstation-local` not found | Run `setup.sh` again, or check `~/.ssh/config` |
| `Connection timed out` | Check the host address, the `LocalSubnet` firewall rule, and `sshd` |
| `Could not resolve hostname` | Use the IPv4 address instead of a name |

## Security

- The key has no passphrase so scripts can run unattended. Protect the Linux
  account and use disk encryption.
- Only the public key is copied to the host.
- The host remains Windows-only; this client does not install or harden the
  host.
- This is a shell and file-transfer tool, not a graphical desktop.
