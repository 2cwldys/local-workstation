# Publishing to GitHub

This repository is ready to publish under the MIT License. The steps below
create a clean public repository without runtime pairing data.

## 1. Check for sensitive files

From the repository root:

```powershell
git status --short
Get-ChildItem -Recurse -File |
    Where-Object { $_.Name -match 'PAIR-REQUEST|HOST-INFO|config\.json|\.pub$|_agent$' } |
    Select-Object FullName
```

The only expected matches are source files, documentation, and the artwork.
There should be **no** private key, no `PAIR-REQUEST.txt`, no `HOST-INFO.txt`,
and no saved client `config.json`.

The `.gitignore` already excludes the common runtime artifacts. It cannot
protect a file that was committed before the rule existed, so check
`git ls-files` after the first commit.

## 2. Create the local repository

```powershell
cd Workstation-Local
git init
git add .
git status --short
```

If your Git creates a `master` branch, rename it before the first push:

```powershell
git branch -M main
```

Set an identity for this repository if you have not set one globally. Use the
email you want visible in the public history; GitHub's noreply address is a
good privacy choice:

```powershell
git config user.name "Your Name"
git config user.email "you@example.com"
```

Commit:

```powershell
git commit -m "Initial release: Workstation Local 1.1.0"
```

## 3. Create the GitHub repository

### Option A: GitHub website

1. Go to <https://github.com/new>.
2. Name it `workstation-local` (or your preferred name).
3. Choose **Public**.
4. Do **not** add a README, `.gitignore`, or license; this repository already
   has them.
5. Create the repository, then connect and push:

   ```powershell
   git remote add origin https://github.com/<your-account>/workstation-local.git
   git push -u origin main
   ```

### Option B: GitHub CLI

Install the CLI if needed:

```powershell
winget install --id GitHub.cli
```

Authenticate and create the repository:

```powershell
gh auth login
gh repo create workstation-local --public --source . --remote origin --push `
  --description "A local-only Windows PC-to-PC agent workstation over SSH, with Windows and Linux clients. No cloud, no port forwarding."
```

## 4. Configure the repository

On GitHub, open **Settings**:

- **Description:** `A local-only Windows PC-to-PC agent workstation over SSH, with Windows and Linux clients. No cloud, no port forwarding.`
- **Topics:** `windows`, `linux`, `ssh`, `powershell`, `bash`, `local-network`,
  `openssh`, `key-auth`, `homelab`, `ai-agent`, `workstation`
- **Social preview:** upload `assets/banner.png`. GitHub recommends a
  1280×640 image; the 2560×1280 render has the same 2:1 shape.
- **Features:** enable **Issues**. Enable **Discussions** if you want a
  question forum.
- **Security:** enable **Private vulnerability reporting** so
  [`SECURITY.md`](../SECURITY.md) has a working path.

The MIT license is detected automatically from `LICENSE`. Confirm it appears
in the repository sidebar.

## 5. Publish a release

```powershell
git tag -a v1.1.0 -m "Workstation Local 1.1.0"
git push origin v1.1.0
```

Then open **Releases** → **Draft a new release**, choose `v1.1.0`, and copy the
1.1.0 section from [`CHANGELOG.md`](../CHANGELOG.md). GitHub also offers a
source ZIP automatically.

For a local distribution ZIP, build it from tracked files so runtime pairing
data cannot sneak in:

```powershell
git archive --format=zip --prefix=Workstation-Local-1.1.0/ `
    -o ..\Workstation-Local-1.1.0.zip HEAD
```

Attach that ZIP only after checking its contents. Never attach a ZIP that
contains generated pairing files or a private key.

## 6. Verify the public tree

```powershell
git ls-files |
    Select-String -Pattern 'PAIR-REQUEST|HOST-INFO|config\.json|\.pub$|id_rsa|id_ed25519|workstation_local_agent'
```

Only expected source and documentation paths should appear. Then clone the
repository into a temporary folder and run the parse check from
[`CONTRIBUTING.md`](../CONTRIBUTING.md). A fresh clone is the best proof that
the public tree is self-contained.

## If a private key was committed

Do not simply delete the file in a new commit. The key remains in history.

1. Revoke the key on the host immediately:
   remove its line from `C:\Users\aiagent\.ssh\authorized_keys`.
2. Remove the file from the repository and from history with
   `git filter-repo` or the BFG Repo-Cleaner.
3. Force-push the rewritten history.
4. Generate a new key and pair the client again.
5. Treat the old key as compromised forever.

This project's design keeps the private key in the client's
`%USERPROFILE%\.ssh` folder, not in the repository, so a normal commit should
never contain one.

## Optional: branch protection

For a small project, a single `main` branch is fine. If you accept outside
contributions, add a branch protection rule that requires the **validate**
workflow to pass before merging. The workflow parses every PowerShell file,
checks the Linux Bash client, runs a sandboxed Linux setup smoke test, and
scans the source for accidental private-key blocks.

## Optional: signed releases

For a higher-assurance release:

```powershell
git config commit.gpgsign true
git tag -s v1.1.0 -m "Workstation Local 1.1.0"
```

Publish the public signing key with your GitHub account and document the
verification command in the release notes. This is optional; the MIT license
and the source tree are the baseline.
