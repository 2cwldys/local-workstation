# Contributing

Thanks for considering a contribution. This project is intentionally small:
a Windows host, a Windows or Linux client, one SSH link, no cloud.

## Ground rules

- **No secrets.** Never commit private keys, `authorized_keys`, pairing files,
  host-info files, passwords, or real host names and IP addresses.
- **No personal paths.** Use `$HOME`, `$env:COMPUTERNAME`, and the existing
  exchange folders instead of a hard-coded user profile.
- **Stay local-first.** The default configuration must remain LAN-only. Do not
  add a cloud broker, a public relay, or a router port-forward requirement.
- **Keep Windows PowerShell 5.1 compatibility.** No PowerShell 7-only syntax.
- **Keep the Linux client Bash 3.2-compatible.** It is a small optional client
  layer; the host remains Windows-only.
- **Keep the agent account standard.** Do not add `aiagent` to
  Administrators or grant it service-control rights.

## Before you open a pull request

1. Parse every PowerShell file:

   ```powershell
   $bad = 0
   Get-ChildItem -Recurse -Filter *.ps1 | ForEach-Object {
       $tokens = $null; $errors = $null
       [System.Management.Automation.Language.Parser]::ParseFile(
           $_.FullName, [ref]$tokens, [ref]$errors) | Out-Null
       if ($errors.Count) { $bad++; $errors | ForEach-Object { Write-Host $_ } }
   }
   if ($bad) { exit 1 }
   ```

2. Parse every Linux client script:

   ```bash
   for file in Client/unix/*.sh; do
       bash -n "$file" || exit 1
   done
   ```

3. Test on disposable Windows VMs or a lab host. Do not run host setup on a
   production machine without a snapshot or a recovery plan. Test the Linux
   client in a disposable Linux VM or container.
4. Test both paths: a new client, and a client whose key is already paired.
5. Update `README.md`, `docs/`, or `CHANGELOG.md` when behavior changes.
6. Check `git diff` for accidental personal data before committing.

## Style

- Match the existing PowerShell style: four spaces, approved verbs, explicit
  parameter blocks, and `Write-Ok` / `Write-Warn` / `Write-Fail` for output.
- Keep the Bash client POSIX-friendly where practical, use four spaces, and
  quote paths. Target Bash 3.2 so macOS does not need a newer shell.
- Prefer the existing helpers in `Host\scripts\_host-common.ps1`,
  `Client\scripts\_client-common.ps1`, and `Client/unix/_common.sh` over new
  dependencies.
- Keep user-facing text plain and specific. Say what happened and what to do
  next.
- Avoid adding a dependency unless it removes a larger problem.

## Commit messages

Use a short imperative subject, for example:

```text
Add a connection test for the workspace
Fix key permissions on non-domain accounts
Document the firewall rollback
```

## Pull request checklist

- [ ] PowerShell parses with zero errors.
- [ ] `bash -n` passes for every file in `Client/unix`.
- [ ] No secrets, private keys, real host names, or personal paths.
- [ ] The LAN-only default is unchanged.
- [ ] New behavior is documented.
- [ ] The change was tested on Windows 10 or 11, and on Linux when the Bash
      client changed.

## License

By contributing, you agree that your contribution is licensed under the MIT
License in [`LICENSE`](LICENSE).
