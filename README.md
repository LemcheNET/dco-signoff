# dco-signoff

`git dco` adds your [Developer Certificate of Origin](https://developercertificate.org/) sign-off to the commits of a pull request that lack one, after you have reviewed them. It is for repositories where an agent or a bot opens the pull requests and a human certifies them before they are merged.

The repository also has `.github/workflows/dco.yml`, the `dco` check that fails a pull request with an unsigned commit.

| File | Purpose |
| :-- | :-- |
| `git-dco-signoff` | The script (bash; needs `git`, `gh` and coreutils). Installed to `~/.local/bin/git-dco-signoff` |
| `Makefile` | `make install`, `make check [REPO=owner/repo]`, `make uninstall`, `make test`, `make signoff PR=<n>` |
| `test/test-dco-signoff.sh` | Offline tests: a fake `gh`, local bare origins and a throwaway SSH signing key. They never call GitHub or touch your clones or git config |
| `.github/workflows/dco.yml` | The `dco` check, for this repository and to copy into others |
| `.github/workflows/test.yml` | Runs `make test` on every pull request |
| `.github/workflows/codeql.yml` | CodeQL, which the `main` ruleset requires. CodeQL does not analyse shell, so it scans the workflows (language `actions`) |
| `docs/review-sign-off-and-merge.md` | The whole routine: read the pull request, sign off, wait for the checks, merge |

## Install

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
2. Lists every commit on the branch without a `Signed-off-by:` line, with author and subject, and every merge commit it will flatten.
3. Asks you to type `yes`. Any other answer changes nothing.
4. In a temporary worktree, rebases the branch with `--signoff` onto the commit where it left its base. This re-signs the commits with your local key. It then force-pushes with a lease, so a push someone else made in the meantime is not overwritten.

**Merge commits are flattened.** A merge commit cannot keep a sign-off through the rebase, and the `dco` check counts merges too. So the commits a merge brought in stay on the branch and are signed, and the merge commits themselves are dropped. If dropping them would change the branch's files, which happens when a merge resolved a conflict, nothing is pushed and you rebase the branch by hand.

This works on branches that are already pushed. Because it rebases, the branch gets **new commit hashes**, so anyone with a local copy must reset it or `git pull --rebase`. It does not pick up newer commits of the base branch, so it cannot add conflicts.

It refuses to run when:

- the clone's `origin` is not the pull request's repository, so it can never rewrite the wrong repository;
- `commit.gpgsign` is not `true` in the clone;
- the pull request is not open;
- the pull request comes from a fork (ask its author to sign off);
- flattening the branch's merge commits would change its files (a merge resolved a conflict);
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

- `make test`: 25 offline cases pass, including flattening merge commits and refusing a merge that resolved a conflict (the 15 from the first version, plus `dco.org`, `dco.projectsDir`, `dco.host`, the environment overriding config, `--check` passing and failing, `-h` and `git dco-signoff` found on `PATH`), and shellcheck is clean. 5 Dec 2026.
- `make install`, `make check` and `make uninstall` were tested in a scratch `HOME` with a scratch global git config, for the default `PREFIX` and another one: the alias is set and removed, `[dco]` is removed, `git dco -h` runs through the alias from a subdirectory, and `make check` fails on a stale script, a missing `gh` login and unsigned clones. `git dco --check` passed against the real github.com login for this clone and for `Sovereign-AI-Workstation/git-ai`. 5 Dec 2026.
- **Not yet tested against a real pull request** as `git dco <n>` (the sign-off itself is covered by the offline tests only), and not against a GitHub Enterprise host.

## Changing this repository

By pull request. Every commit is signed off (`git commit -s`), and `make test` must pass.

## Licence

MIT; see [LICENSE](LICENSE).

## Origin

Extracted from the private `linux-hello-workstation` tooling, where `scripts/dco-signoff.sh` certified the pull requests in the Linux Hello repositories. The defaults that named those repositories were removed. The script now works on any GitHub repository, as the git extension `git dco`.
