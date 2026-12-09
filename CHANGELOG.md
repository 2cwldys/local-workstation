# Changelog

All notable changes to this project are documented here.

## 1.0.0 - 2026-12-08

Initial public release.

- Host kit: OpenSSH Server installation, `aiagent` standard account, workspace
  and logs, `LocalSubnet`-scoped firewall rule, host information file, and
  readiness checks.
- Client kit: Ed25519 key generation, managed `workstation-local` SSH alias,
  pairing request, end-to-end connection test, interactive menu, key
  permission repair, and public-key display.
- Pairing: public-key handoff through a desktop exchange folder; no cloud
  broker and no private key copied to the host. If antivirus blocks an
  overwrite, the client and host use a timestamped fallback file.
- Hardening: password authentication off, public-key authentication on, auth
  attempt limit, and keepalive settings.
- Documentation: architecture, security model, troubleshooting, customization,
  and publishing guide.
- Artwork: logo, banner, how-it-works diagram, and security-model diagram.
- License: MIT.
