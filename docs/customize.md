# Customization

The defaults are deliberately conservative. If you change them, change both
sides of the link and test again.

## Change the SSH alias

The alias is what you type after `ssh`. The default is `workstation-local`.

1. Edit `Client\scripts\_client-common.ps1`:

   ```powershell
   $script:DefaultAlias = 'my-host'
   ```

2. Delete the saved client state so the new default is used:

   ```powershell
   Remove-Item "$env:APPDATA\WorkstationLocal\config.json" -Force
   ```

3. Re-run `Client\1-Setup-Client.cmd`. It replaces the managed block in
   `%USERPROFILE%\.ssh\config`.

Existing terminals may cache the old alias; open a new one.

On Linux, pass the new alias to the setup script; it rewrites the managed
block and saves the alias for later tests:

```bash
./Client/unix/setup.sh --host <address> --alias my-host
./Client/unix/test.sh
```

## Change the agent user name

The default local account is `aiagent`. Changing it is possible but touches
more places:

1. In `Host\scripts\_host-common.ps1`, change:

   ```powershell
   $script:AgentUser = 'myagent'
   ```

2. In `Client\scripts\_client-common.ps1`, change:

   ```powershell
   $script:DefaultUser = 'myagent'
   ```

   On Linux, change `WS_DEFAULT_USER` in `Client/unix/_common.sh`, or pass
   `--user myagent` to `setup.sh`.

3. Update the hard-coded workspace text in
   `Client\scripts\Test-Connection.ps1`, `Client/unix/test.sh`, and the
   examples in `README.md` and `docs/`.
4. Remove the old saved client state and re-run both setups.
5. If the old account exists, remove it only after the new link works.

The host setup creates the account, profile, `.ssh`, workspace, and logs using
the new name. The firewall rule and SSH port do not depend on the user name.

## Change the SSH port

The default is TCP 22. A non-standard port reduces noise from automated
scanners, but it is not a security control by itself.

On the host, edit `C:\ProgramData\ssh\sshd_config`:

```text
Port 2222
```

Recreate the firewall rule for the new port:

```powershell
Remove-NetFirewallRule -DisplayName 'Workstation Local SSH'
New-NetFirewallRule -DisplayName 'Workstation Local SSH' `
    -Direction Inbound -Action Allow -Protocol TCP -LocalPort 2222 `
    -RemoteAddress LocalSubnet -Profile Any | Out-Null
Restart-Service sshd
```

On the client:

```powershell
Client\1-Setup-Client.cmd -Port 2222
Client\2-Test-Connection.cmd
```

On Linux, use `./Client/unix/setup.sh --host <address> --port 2222`, then
`./Client/unix/test.sh`.

`Host\1-Setup-Host.cmd` always recreates the rule for port 22. If you re-run
host setup after changing the port, recreate the rule again or edit the setup
script's `-LocalPort 22` value.

## Restrict the firewall to one subnet

`LocalSubnet` covers every subnet the host is directly attached to. For a
stricter scope, replace it with your LAN CIDR in
`Host\scripts\Setup-Host.ps1`:

```powershell
New-NetFirewallRule -DisplayName $script:FirewallRule `
    -Direction Inbound -Action Allow -Protocol TCP -LocalPort 22 `
    -RemoteAddress 192.168.1.0/24 -Profile Any -EdgeTraversalPolicy Block | Out-Null
```

Then re-run host setup. Confirm with:

```powershell
Get-NetFirewallAddressFilter -AssociatedNetFirewallRule (
    Get-NetFirewallRule -DisplayName 'Workstation Local SSH'
) | Format-List RemoteAddress
```

If the client is on a different subnet, the rule will block it. Add that
subnet explicitly or use a routed private network.

## Add more clients

Repeat the client setup on each PC, then pair each request file:

1. On a Windows client, run `Client\1-Setup-Client.cmd` and enter the host
   address. On Linux, run `Client/unix/setup.sh --host <address>`.
2. Move the newest `PAIR-REQUEST*.txt` to the host (Windows) or use the
   printed `~/Workstation-Local-Exchange/PAIR-REQUEST.txt` (Linux).
3. On the host, run `Host\2-Pair-Client.cmd` and select the file, or pass the
   public key with `-PublicKey`.
4. Test the new client with `Client\2-Test-Connection.cmd` or
   `Client/unix/test.sh`.
5. Optionally run `Host\3-Harden-SSH.cmd` again; it is idempotent.

Each client gets its own key line in `authorized_keys`. Revoke one without
affecting the others. See [`security.md`](security.md#revoking-a-client).

## Give the agent access to a folder

By default, `aiagent` can use its profile and workspace. To grant modify access
to one additional folder:

```powershell
icacls "D:\Shared" /grant "$($env:COMPUTERNAME)\aiagent:(OI)(CI)M"
```

`M` means modify; it does not grant take-ownership or change-permissions
rights. To remove the grant later:

```powershell
icacls "D:\Shared" /remove "$($env:COMPUTERNAME)\aiagent"
```

If the folder is a network share, update both the NTFS permissions and the
share permissions. Test with:

```powershell
ssh workstation-local "New-Item D:\Shared\agent-test.txt -ItemType File"
```

Do not add `aiagent` to Administrators to solve a permission problem. Grant the
narrowest folder or task that is actually needed.

## Run a privileged task

Do not promote the agent account. If a recurring action needs administrator
rights, create a narrowly scoped Scheduled Task:

- Run it as a dedicated account or `SYSTEM`.
- Give it one action, with fixed arguments.
- Do not let the agent edit the task definition.
- Log the result to a file the agent can read.

The agent can then request the task, but cannot change what it does. This is a
separate design decision; review it before adding it.

## Uninstall

### Host

In an elevated PowerShell window:

```powershell
Stop-Service sshd
Set-Service sshd -StartupType Disabled
Remove-NetFirewallRule -DisplayName 'Workstation Local SSH'
Remove-LocalUser -Name aiagent
Remove-Item 'C:\Users\aiagent' -Recurse -Force
Remove-Item 'C:\ProgramData\WorkstationLocal' -Recurse -Force
```

If this machine does not need OpenSSH Server for anything else, remove the
optional feature:

```powershell
Remove-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
```

The setup also sets a default shell under `HKLM:\SOFTWARE\OpenSSH`. Remove it
only if you do not need it for another SSH setup:

```powershell
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -ErrorAction SilentlyContinue
```

Log the agent off before removing the account. `Remove-LocalUser` removes the
account, but the profile folder may need the explicit removal above.

### Client

1. Open `%USERPROFILE%\.ssh\config` and delete the block between
   `# >>> Workstation Local >>>` and `# <<< Workstation Local <<<`.
2. Remove the key and local state:

   ```powershell
   Remove-Item "$HOME\.ssh\workstation_local_agent" -Force
   Remove-Item "$HOME\.ssh\workstation_local_agent.pub" -Force
   Remove-Item "$env:APPDATA\WorkstationLocal" -Recurse -Force
   Remove-Item "$([Environment]::GetFolderPath('Desktop'))\Workstation-Local-Exchange" -Recurse -Force
   ```

3. Remove the matching public key from the host's `authorized_keys` (see
   [`security.md`](security.md#revoking-a-client)).

On Linux:

```bash
# Delete only the managed block, or remove the whole file if you own it.
rm -f ~/.ssh/workstation_local_agent ~/.ssh/workstation_local_agent.pub
rm -rf ~/.config/workstation-local ~/Workstation-Local-Exchange
```

Then edit `~/.ssh/config` and delete the block between
`# >>> Workstation Local >>>` and `# <<< Workstation Local <<<`, and remove the
matching public key from the host.

## Rebrand the project

If you fork and rename it:

1. Replace `Workstation Local` and `workstation-local` consistently in the
   scripts (including `Client/unix`), README, docs, and artwork.
2. Keep the SSH config markers unique so they do not collide with other tools.
3. Update the copyright line in `LICENSE` if you publish your fork.
4. Re-render the SVG artwork after changing text.

See [`publishing.md`](publishing.md) for the release steps.
