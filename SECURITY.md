# Security policy

## Supported versions

| Version | Supported |
|---|---|
| 1.x | Yes |
| Earlier | No |

## Reporting a vulnerability

Please **do not open a public issue** for a security problem.

Use GitHub's private vulnerability reporting:

1. Open the repository on GitHub.
2. Go to **Security** → **Advisories** → **Report a vulnerability**.
3. Include the affected version, Windows build, a short reproduction, and the
   impact you observed.

If private reporting is not enabled, open a minimal public issue asking the
maintainer to enable it. Do not include exploit details, private keys, host
names, IP addresses, or logs that contain them.

You can expect an initial response within a few days. This is a volunteer
project, so please allow reasonable time for a fix.

## Scope

In scope:

- The PowerShell host and Windows client setup, pairing, test, and hardening
  scripts in this repository.
- The Bash client scripts in `Client/unix`.
- The default firewall, account, and SSH configuration produced by those
  scripts.
- The client key handling and SSH config management on Windows and Linux.

Out of scope:

- Vulnerabilities in Windows, OpenSSH, PowerShell, or third-party tools.
  Report those upstream.
- A host that was deliberately reconfigured to expose SSH to the internet.
- Attacks that require administrator rights or physical access to either PC.
- A compromised local network. This project assumes the LAN is trusted enough
  for SSH, but it does not claim to make an untrusted LAN safe.

## Security expectations

- Run `Host\3-Harden-SSH.cmd` after the first successful key login.
- Keep `aiagent` a standard user.
- Do not port-forward TCP 22 on the router. This project is local-only.
- Use disk encryption on the client that holds the private key.
- On Linux, confirm `~/.ssh/local_workstation_agent` is mode `600`.
- Review `C:\Users\aiagent\.ssh\authorized_keys` periodically.
- Keep the host and client operating systems and OpenSSH updated.

The full threat model and revocation steps are in
[`docs/security.md`](docs/security.md).
