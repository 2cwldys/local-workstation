# Changelog

All notable changes to this project are documented here.

## 1.2.0 - 2026-12-11

- Renamed the project to Local Workstation across the scripts, documentation,
  artwork, and release artifacts.
- Renamed the SSH alias to `local-workstation`, the client key to
  `local_workstation_agent`, the exchange folder to
  `Local-Workstation-Exchange`, and the saved state folders to
  `LocalWorkstation` and `local-workstation`.
- Renamed the host firewall rule to `Local Workstation SSH` and updated the
  pairing labels.
- Existing 1.1.0 hosts should re-run host setup to apply the new firewall rule
  name. Existing clients must remove the previous managed SSH block, re-run
  setup, and re-pair to use the new alias and key path.

## 1.1.0 - 2026-12-09

- Added a barebones Linux client in `Client/unix`: key generation, managed
  `~/.ssh/config` block, pairing request, connection test, and menu.
- Added direct public-key pairing on the host with
  `Host\2-Pair-Client.cmd -PublicKey "ssh-ed25519 ..."`.
- Clarified the project scope in the README: trusted local network only, and
  intended for keeping older Windows PCs useful as agent workstations.
- Added Linux and Bash details to the architecture, security, customization,
  troubleshooting, and contribution docs.
- Added a Linux validation job that parses the Bash client and runs a sandboxed
  setup smoke test.
- Added `*.sh text eol=lf` to `.gitattributes` so Linux scripts stay executable
  and CRLF-free on Windows checkouts.

## 1.0.0 - 2026-12-08

Initial public release.

- Host kit: OpenSSH Server installation, `aiagent` standard account, workspace
  and logs, `LocalSubnet`-scoped firewall rule, host information file, and
  readiness checks.
- Client kit: Ed25519 key generation, managed `local-workstation` SSH alias,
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
