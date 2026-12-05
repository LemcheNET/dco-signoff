# dco-signoff

`dco-signoff` adds your [Developer Certificate of Origin](https://developercertificate.org/) sign-off to the commits of a pull request that lack one, after you have reviewed them. It is for repositories where an agent or a bot opens the pull requests and a human certifies them before they are merged.

The repository also has `.github/workflows/dco.yml`, the `dco` check that fails a pull request with an unsigned commit.

## Start here

```sh
make install                                      # link dco-signoff into ~/.local/bin
cd ~/projects/<owner>/<repo> && dco-signoff 42    # PR 42 of the clone you are in
dco-signoff 42 <owner>/<repo>                     # from anywhere: the clone is ~/projects/<owner>/<repo>
```

[docs/review-sign-off-and-merge.md](docs/review-sign-off-and-merge.md) is the whole routine: read the pull request, sign off, wait for the checks, merge.

## What it does

1. Finds the pull request's head and base branches with `gh pr view`, on the GitHub host of the clone's `origin` (github.com or GitHub Enterprise).
2. Lists every commit on the branch without a `Signed-off-by:` line, with author and subject.
3. Asks you to type `yes`. Any other answer changes nothing.
4. In a temporary worktree, rebases the branch with `--signoff` onto the commit where it left its base. This re-signs the commits with your local key. It then force-pushes with a lease, so a push someone else made in the meantime is not overwritten.

This works on branches that are already pushed. Because it rebases, the branch gets **new commit hashes**, so anyone with a local copy must reset it or `git pull --rebase`. It does not pick up newer commits of the base branch, so it cannot add conflicts.

It refuses to run when:

- the clone's `origin` is not the pull request's repository, so it can never rewrite the wrong repository;
- `commit.gpgsign` is not `true` in the clone;
- the pull request is not open;
- the pull request comes from a fork (ask its author to sign off);
- the branch contains merge commits, which the rebase would flatten (rebase the branch first);
- `gh` is missing or not authenticated to the clone's host.

## Which repository and which clone

| You run | Repository | Clone |
| :-- | :-- | :-- |
| `dco-signoff 42` | the `origin` of the clone you are in | that clone |
| `dco-signoff 42 owner/repo` | `owner/repo` | `$DCO_CLONE_DIR`, default `~/projects/owner/repo` |
| `dco-signoff 42 repo` | `$DCO_ORG/repo`, or else the owner of the clone you are in | as above |

The GitHub host is the one in the clone's `origin`. Only that host's `gh` login is checked, so a stale token for another host does not get in the way. When `origin` uses an ssh alias from `~/.ssh/config`, set `DCO_HOST` to the real host, for example `DCO_HOST=github.example.com`.

## Requiring sign-off in a repository

1. Copy `.github/workflows/dco.yml` into the repository.
2. Add `dco` as a required status check in the ruleset for its default branch.
3. Contributors sign their own commits with `git commit -s`. A maintainer certifies commits by agents or bots with `dco-signoff <pr>`.

## Layout

| Path | What |
| :-- | :-- |
| `dco-signoff` | The script (bash; needs `git` and `gh`) |
| `test/test-dco-signoff.sh` | Offline tests: a fake `gh`, local bare origins and a throwaway SSH signing key. They never call GitHub or touch your clones or git config |
| `.github/workflows/dco.yml` | The `dco` check, for this repository and to copy into others |
| `.github/workflows/test.yml` | Runs `make test` on every pull request |
| `Makefile` | `make signoff PR=<n> [REPO=...]`, `make test`, `make install`, `make uninstall` |

## Changing this repository

By pull request. Every commit is signed off (`git commit -s`), and `make test` must pass.

## Licence

MIT; see [LICENSE](LICENSE).

## Origin

Extracted from the private `linux-hello-workstation` tooling, where `scripts/dco-signoff.sh` certified the pull requests in the Linux Hello repositories. The defaults that named those repositories were removed. The script now works on any GitHub repository.
