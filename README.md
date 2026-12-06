<img src="icons/git-dco.svg" alt="git-dco icon: a signed certificate with a green check" width="96" align="right">

# git-dco

[![Release](https://github.com/LemcheNET/git-dco/actions/workflows/release.yml/badge.svg)](https://github.com/LemcheNET/git-dco/actions/workflows/release.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/LemcheNET/git-dco/badge)](https://scorecard.dev/viewer/?uri=github.com/LemcheNET/git-dco)
[![Quality Gate Status](https://sonarcloud.io/api/project_badges/measure?project=LemcheNET_git-dco&metric=alert_status)](https://sonarcloud.io/summary/new_code?id=LemcheNET_git-dco)

`git dco` adds your [Developer Certificate of Origin](https://developercertificate.org/) sign-off to the commits of a pull request that lack one, after you have reviewed them. It is for repositories where an agent or a bot opens the pull requests and a human certifies them before they are merged.

The repository also has `.github/workflows/dco.yml`, the `dco` check that fails a pull request with an unsigned commit.

| File | Purpose |
| :-- | :-- |
| `git-dco-signoff` | The script (bash; needs `git`, `gh` and coreutils). Installed to `~/.local/bin/git-dco-signoff` |
| `Makefile` | `make install`, `make check [REPO=owner/repo]`, `make uninstall`, `make test`, `make signoff PR=<n>` |
| `test/test-dco-signoff.sh` | Offline tests: a fake `gh`, local bare origins and a throwaway SSH signing key. They never call GitHub or touch your clones or git config |
| `.github/workflows/dco.yml` | The `dco` check, for this repository and to copy into others |
| `.github/workflows/test.yml` | Runs `make test` on every pull request |
| `.github/workflows/release.yml` | Builds and smoke-tests the `.deb` on pull requests; on `main` releases it and adds it to the apt repository |
| `.github/workflows/dependency-review.yml`, `scorecard.yml` | Dependency review of pull requests, and OpenSSF Scorecard |
| `SECURITY.md` | How to report a vulnerability, and how to verify a release |
| `CONTRIBUTING.md` | How to change this repository: sign-off, signed commits, tests, checks |
| `packaging/nfpm.yaml`, `VERSION` | The `.deb` package and its version |
| `.github/workflows/codeql.yml` | CodeQL, which the `main` ruleset requires. CodeQL does not analyse shell, so it scans the workflows (language `actions`) |
| `docs/review-sign-off-and-merge.md` | The whole routine: read the pull request, sign off, wait for the checks, merge |
| `icons/git-dco.svg` | The icon, also used on <https://products.lemche.net> |

## Install

### With apt

`git-dco` is in the [LemcheNET apt repository](https://products.lemche.net/#apt) (Debian, Ubuntu, Kubuntu, KDE neon). Add the repository once, then install:

```sh
curl -fsSLo /tmp/lemchenet-archive-keyring.deb https://products.lemche.net/apt/lemchenet-archive-keyring.deb
sudo apt install /tmp/lemchenet-archive-keyring.deb
sudo apt update
sudo apt install git-dco
git dco --check
```

The package installs `/usr/bin/git-dco-signoff` and links `/usr/bin/git-dco` to it, so git runs it as `git dco` without an alias, for every user. It depends on `gh`; log in with `gh auth login` once. Your `[dco]` settings stay in your own git config. git prefers `/usr/bin/git-dco` to an `alias.dco`, so once the package is installed, `git dco` runs the packaged copy even where `make install` set the alias. To drop the old copy but keep your settings: `rm ~/.local/bin/git-dco-signoff && git config --global --unset alias.dco` (`make uninstall` would also remove the `[dco]` section). The package also ships the `dco` workflow as `/usr/share/doc/git-dco/examples/dco.yml`. The `.deb` is attached to each [release](https://github.com/LemcheNET/git-dco/releases) too.

### From the checkout

This is also the way to install on macOS. The script runs on the system `/bin/bash` (3.2) and BSD tools, so you need only `gh` beyond what macOS ships (`brew install gh`).

```sh
make install     # copies git-dco-signoff to ~/.local/bin, sets alias.dco in ~/.gitconfig
make check       # script current, alias set, gh logged in; in a clone also its origin and signing
make uninstall   # removes the script, alias.dco and the [dco] section
```

There is no Ansible role: `make install` copies the script and sets the alias itself. The alias is

```ini
[alias]
	dco = !"$HOME/.local/bin/git-dco-signoff"
```

so git's shell expands `$HOME` per user. Because the script is named `git-dco-signoff`, `git dco-signoff` works too when `~/.local/bin` is on `PATH`. `PREFIX=/other/bin make install` installs elsewhere and puts that absolute path in the alias.

## Set up commit signing

`git dco` rebases the branch, which re-signs every commit with your key, so it refuses to run unless `commit.gpgsign` is `true` in the clone, and `--check` also wants `user.signingkey`. A repository that requires signed commits also rejects unsigned pushes. Do this once per machine.

A sign-off and a signature are different things. The `Signed-off-by:` line is a declaration that you may submit the code (the DCO). The signature proves the commit came from you. `git dco` adds the first and keeps the second.

These steps use one SSH key for github.com. It does two jobs: it logs you in when you push and pull, and it signs your commits. They work on Linux, macOS and in Git Bash on Windows.

### 1. Create the key

```sh
ssh-keygen -t ed25519 -C "github.com" -f ~/.ssh/id_ed25519_github
ssh-add ~/.ssh/id_ed25519_github
```

Set a passphrase. `ssh-add` loads the key into your SSH agent, so you are not asked for the passphrase on every commit.

### 2. Configure SSH

Add this to `~/.ssh/config`:

```sshconfig
Host github.com
    HostName github.com
    User git
    IdentityFile ~/.ssh/id_ed25519_github
    IdentitiesOnly yes
    AddKeysToAgent yes
```

`IdentitiesOnly yes` makes SSH offer only this key. Without it, SSH may offer another key from your agent first and log you in as the wrong account.

### 3. Upload the key to GitHub

The key has to be uploaded **twice**, once as an authentication key and once as a signing key. These are two separate entries: with only the first, pushing works but your commits show as **Unverified**; with only the second, pushing fails.

With `gh` (which `git dco` needs anyway):

```sh
gh auth refresh -h github.com -s admin:public_key,admin:ssh_signing_key
gh ssh-key add ~/.ssh/id_ed25519_github.pub --type authentication --title "$(hostname)"
gh ssh-key add ~/.ssh/id_ed25519_github.pub --type signing --title "$(hostname)"
```

Or in the browser: <https://github.com/settings/keys>, **New SSH key**, paste `~/.ssh/id_ed25519_github.pub`, once with **Key type: Authentication Key** and once with **Key type: Signing Key**.

### 4. Configure git

```sh
git config --global user.name 'Your Name'
git config --global user.email you@example.com
git config --global user.signingkey ~/.ssh/id_ed25519_github.pub
git config --global gpg.format ssh
git config --global gpg.ssh.allowedSignersFile ~/.ssh/allowed_signers
git config --global commit.gpgsign true
git config --global tag.gpgsign true
git config --global url.git@github.com:.insteadOf https://github.com/
```

`user.email` must be one of the addresses under **Settings → Emails** on GitHub (the `…@users.noreply.github.com` address counts). If it is not, GitHub shows your commits as **Unverified**. The `url` rule makes git use SSH even when you clone from an HTTPS URL.

Then add your own key to the signers git trusts when it checks signatures locally:

```sh
echo "$(git config --get user.email) namespaces=\"git\" $(cat ~/.ssh/id_ed25519_github.pub)" >> ~/.ssh/allowed_signers
```

**Only for some repositories.** To sign, or use a different name and email, only in the clones under one folder (for example `dco.projectsDir`), put the `user.*`, `gpg.*`, `commit.gpgsign` and `tag.gpgsign` settings in a separate file instead of `--global`, and include it by folder:

```sh
git config --file ~/.gitconfig-github user.signingkey ~/.ssh/id_ed25519_github.pub   # and the other settings above
git config --global includeIf.gitdir:~/projects/.path ~/.gitconfig-github
```

Keep the trailing `/` in `gitdir:~/projects/`. Without it, the rule does not apply to the repositories under that folder.

### 5. Check that it works

```sh
ssh -T git@github.com                       # Hi <your login>! You've successfully authenticated...

# inside a clone
git config --show-origin user.email
git config --show-origin user.signingkey
git commit --allow-empty -s -m "Test commit signing"
git log --show-signature -1                 # Good "git" signature for you@example.com
git reset --soft HEAD~1                     # drop the test commit, keep your files
git dco --check                             # commit.gpgsign is true; user.signingkey set
```

After you push a signed commit, GitHub shows it as **Verified**.

### Troubleshooting

| Symptom | Likely cause |
| :-- | :-- |
| `Permission denied (publickey)` | Key not uploaded as an authentication key, or `IdentitiesOnly yes` missing and another key was offered |
| Commit is signed but **Unverified** on GitHub | Key not uploaded as a signing key, or `user.email` is not an address on your GitHub account |
| Commits are not signed, or use the wrong email | The clone is outside the `includeIf` folder, or the trailing `/` is missing in `gitdir:` |
| `gpg.ssh.allowedSignersFile needs to be configured` | `gpg.ssh.allowedSignersFile` or the `~/.ssh/allowed_signers` file is missing |
| `git dco` says commit signing is not enabled | `commit.gpgsign` is not `true` for that clone: `git config --show-origin commit.gpgsign` there |
| Asked for the passphrase on every commit | The key is not in the agent: `ssh-add ~/.ssh/id_ed25519_github` |

Use this key for GitHub only, and remove **both** entries under **Settings → SSH and GPG keys** when you retire the machine.

## Usage

```sh
cd ~/projects/<owner>/<repo> && git dco 42   # PR 42 of the clone you are in
git dco 42 <owner>/<repo>                    # from anywhere: the clone is <dco.projectsDir>/<owner>/<repo>
git dco 42 <repo>                            # the owner is dco.org
git dco --check [<owner>/<repo>]             # resolved settings, then gh, the clone and signing; non-zero if not ready
git dco -h                                   # the help
```

## Config

Settings live in git config under `[dco]`, read with `git config --get`: global, or in one clone's own config. For one run, an environment variable overrides each.

| Key | Default | Meaning | One-run override |
| :-- | :-- | :-- | :-- |
| `dco.org` | the owner of the clone you are in | Owner for a bare `<repo>` argument | `DCO_ORG` |
| `dco.projectsDir` | `~/projects` | Where clones live as `<owner>/<repo>` (`~` is expanded) | `DCO_PROJECTS_DIR` |
| `dco.host` | the host in the clone's `origin` | GitHub host, when `origin` uses an ssh alias from `~/.ssh/config` | `DCO_HOST` |
| (none) | `<dco.projectsDir>/<owner>/<repo>` | The clone itself | `DCO_CLONE_DIR` |

```sh
git config --global dco.org Sovereign-AI-Workstation
git config --global dco.projectsDir '~/src'
git config dco.host github.example.com      # in one clone whose origin is an ssh alias
```

## What it does

1. Finds the pull request's head and base branches with `gh pr view`, on the GitHub host of the clone's `origin` (github.com or GitHub Enterprise), and fetches them.
2. Lists every commit on the branch without a `Signed-off-by:` line, with author and subject, and every merge commit it will flatten, or says that the merges stay (see below).
3. Asks you to type `yes`. Any other answer changes nothing.
4. In a temporary worktree, rebases the branch with `--signoff` onto the commit where it left its base. This re-signs the commits with your local key. It then force-pushes with a lease, so a push someone else made in the meantime is not overwritten.

**Merge commits are flattened when that keeps the files.** A merge commit cannot keep a sign-off through the rebase, and the `dco` check counts merges too. So by default the commits a merge brought in stay on the branch and are signed, and the merge commits themselves are dropped. Before it asks you anything, `git dco` tries this flattening once, unsigned and without pushing.

**A merge that resolved a conflict stays, and is signed in place.** Flattening such a merge would hit the conflict again, or change the branch's files. This happens when a pull request was brought up to date with its base after another pull request merged first. Then `git dco` keeps the shape of the branch: every commit without a sign-off, the merge included, is recreated with the same files, the same parents and author, and your sign-off, and is signed with your key. Commits before the first one that changes keep their hashes, so a commit you had already signed and signed off stays exactly as it was.

This works on branches that are already pushed. Because it rebases, the branch gets **new commit hashes**, so anyone with a local copy must reset it or `git pull --rebase`. It does not pick up newer commits of the base branch, so it cannot add conflicts.

It refuses to run when:

- the clone's `origin` is not the pull request's repository, so it can never rewrite the wrong repository;
- `commit.gpgsign` is not `true` in the clone;
- the pull request is not open;
- the pull request comes from a fork (ask its author to sign off);
- the signed branch would have different files from the pull request's branch (this cannot happen by design; the check stays as a guard);
- `gh` is missing or not authenticated to the clone's host.

## Which repository and which clone

| You run | Repository | Clone |
| :-- | :-- | :-- |
| `git dco 42` | the `origin` of the clone you are in | that clone |
| `git dco 42 owner/repo` | `owner/repo` | `DCO_CLONE_DIR`, default `<dco.projectsDir>/owner/repo` |
| `git dco 42 repo` | `<dco.org>/repo`, or else the owner of the clone you are in | as above |

The GitHub host is the one in the clone's `origin`. Only that host's `gh` login is checked, so a stale token for another host does not get in the way. When `origin` uses an ssh alias from `~/.ssh/config`, set `dco.host` to the real host, for example `git config dco.host github.example.com` in that clone.

## Requiring sign-off in a repository

1. Copy `.github/workflows/dco.yml` into the repository.
2. Add `dco` as a required status check in the ruleset for its default branch.
3. Contributors sign their own commits with `git commit -s`. A maintainer certifies commits by agents or bots with `git dco <pr>`.

## Status

- `make test`: 29 offline cases pass and shellcheck is clean, 6 Dec 2026. They include flattening merge commits, signing in place when a merge resolved a conflict (the merge stays, every commit is signed off, the files do not change), and keeping a signed-off commit's hash when only the merge after it needs a sign-off (the base merged into the branch). The bash 3.2 run of the new cases is **untested** locally; CI runs them on macOS.
- macOS: the tests pass under bash 3.2 (the official `bash:3.2` image, 5 Dec 2026). CI runs them on a macOS runner with `/bin/bash`, then `make install` and `make uninstall` in a scratch `HOME`.
- `make install`, `make check` and `make uninstall` were tested in a scratch `HOME` with a scratch global git config, for the default `PREFIX` and another one: the alias is set and removed, `[dco]` is removed, `git dco -h` runs through the alias from a subdirectory, and `make check` fails on a stale script, a missing `gh` login and unsigned clones. `git dco --check` passed against the real github.com login for this clone and for `LemcheNET/git-ai`. 5 Dec 2026.
- **Not yet tested against a real pull request** as `git dco <n>` (the sign-off itself is covered by the offline tests only), and not against a GitHub Enterprise host.

## Changing this repository

By pull request, with signed and signed-off commits; see [CONTRIBUTING.md](CONTRIBUTING.md).

To release, raise `VERSION` in a pull request. When it reaches `main`, the `Release` workflow tests, builds `git-dco_<VERSION>_all.deb` with nfpm, attests it, creates the release `v<VERSION>`, and asks `LemcheNET/lemchenet.github.io` to add it to the apt repository (the nightly rebuild there catches a failed request). `make deb` builds the same package locally (needs nfpm).

## Licence

MIT; see [LICENSE](LICENSE).

## Origin

Extracted from the private `linux-hello-workstation` tooling, where `scripts/dco-signoff.sh` certified the pull requests in the Linux Hello repositories. The defaults that named those repositories were removed. The script now works on any GitHub repository, as the git extension `git dco`.
