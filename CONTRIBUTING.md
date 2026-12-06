# Contributing to git-dco

Thank you for helping. `git dco` runs inside other people's repositories and is installed from the
LemcheNET apt repository, so git-dco is treated as supply-chain software: every change is reviewed,
signed, certified and checked before it reaches `main`, and nothing reaches a release without the
same checks.

**Security problems are not issues.** Report them privately as described in
[SECURITY.md](SECURITY.md).

For anything larger than a fix, open an issue first, so we can agree on the approach before you
spend time on it.

## Set up once

1. **Sign your commits.** `main` accepts only signed commits. An SSH key works; see
   [Set up commit signing](https://github.com/LemcheNET/git-dco#set-up-commit-signing) in the
   git-dco README. GitHub must show your commits as **Verified**.
2. **Sign off your commits** with `git commit -s`. The `Signed-off-by:` line certifies the
   [Developer Certificate of Origin](https://developercertificate.org/): that you wrote the change
   or have the right to submit it under this repository's MIT licence. If an AI assistant helped,
   you have reviewed what it wrote and take responsibility for it; pull requests opened by an agent
   or a bot are certified by a maintainer with `git dco <pr>`.
3. Install `shellcheck`. The tests need nothing else beyond what the script needs.

## Make the change

- Keep `git-dco-signoff` one self-contained bash file that runs on **bash 3.2** (macOS `/bin/bash`) and
  with BSD tools: no `declare -A`, `${var,,}`, `mapfile`, `readarray` or GNU-only flags.
- No new runtime dependency without an issue first: every one becomes a `Depends:` of the `.deb`.
- Add or change a test in `test/test-dco-signoff.sh` for every behaviour you change.
- Update `README.md` in the same pull request. In its **Status** section, say what you tested, how
  and when, and mark what you did not test as untested.

What must stay true in git-dco:

- **The refusals stay.** `git dco` refuses to run when the clone's `origin` is not the pull
  request's repository, when commit signing is off, when the pull request is closed or comes from
  a fork, and when the signed branch would have different files from the pull request's branch. A
  change may add refusals, never remove one.
- **Nothing is rewritten without a typed `yes`,** and the push is always `--force-with-lease`.
- **Tests never call GitHub** or touch the user's clones or git config: they use the fake `gh`,
  local bare origins and a throwaway signing key in `test/`.

Run the same checks as CI before you push:

```sh
make test        # the offline tests, then shellcheck
make deb         # optional: build the .deb (needs nfpm)
```

## Open the pull request

Push a branch and open a pull request to `main`. It can merge when:

| Check | What it runs |
| :-- | :-- |
| `dco` | every commit has a `Signed-off-by:` line |
| `test`, `test (macOS, bash 3.2)` | `make test` on Ubuntu, the tests and `make install` / `make uninstall` on macOS |
| `Build and smoke-test .deb` | builds the package, installs it with apt, runs `git dco -h` through git, purges it |
| `dependency-review` | no new dependency with a known vulnerability or a non-open-source licence |
| CodeQL: `analyze (actions)` | code scanning, no new error or high-severity alert |
| `SonarQube Cloud` | SonarQube Cloud analysis from CI; the quality gate on new code |

The branch rules also require signed commits, a linear history (squash or rebase, no merge
commits) and resolved conversations.

Forgot a sign-off? `git rebase --signoff origin/main && git push --force-with-lease`.

## Workflows and dependencies

- Every action is pinned to a full commit SHA with its version in a comment
  (`uses: actions/checkout@<sha> # v7.0.1`); the repository refuses unpinned actions. Dependabot
  proposes updates weekly.
- Give a workflow the least permissions it needs, at job level. Only the `Publish release` job
  may write, and it runs nothing but pinned GitHub actions and `gh`.
- A tool a workflow downloads is pinned to a version and checked against its sha256, like nfpm in
  `release.yml`.

## Releasing (maintainers)

Raise `VERSION` in a pull request. When it reaches `main`, the `Release` workflow builds the
`.deb`, attests its build provenance, creates the immutable release `v<VERSION>` and adds it to the
apt repository. Release tags cannot be moved or deleted. [SECURITY.md](SECURITY.md) explains how to
verify a release.
