#!/usr/bin/env bash
# shellcheck disable=SC2015  # ok() always succeeds, so "test && ok || nok" never runs both
# Tests for git-dco-signoff with a fake gh, local bare "origins" and an ephemeral SSH signing key.
# Never calls GitHub and never touches your clones or your git config.
#   bash test/test-dco-signoff.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
script="$here/../git-dco-signoff"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/home"
pass=0; fail=0
ok()  { pass=$((pass + 1)); echo "ok   $1"; }
nok() { fail=$((fail + 1)); echo "FAIL $1"; local d="${2:-}"; echo "     ${d//$'\n'/$'\n'     }"; }

# The caller's settings must not leak in; the test only ever sees its own clones.
unset DCO_ORG DCO_CLONE_DIR DCO_HOST DCO_PROJECTS_DIR DCO_HOST GH_HOST
export HOME="$work/home" GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Dev GIT_AUTHOR_EMAIL=dev@example.com GIT_COMMITTER_NAME=Dev GIT_COMMITTER_EMAIL=dev@example.com
ssh-keygen -q -t ed25519 -N "" -f "$work/key" >/dev/null
printf 'dev@example.com %s\n' "$(cut -d' ' -f1,2 "$work/key.pub")" >"$work/allowed"
git config --global init.defaultBranch main
git config --global gpg.format ssh
git config --global user.signingkey "$work/key.pub"
git config --global gpg.ssh.allowedSignersFile "$work/allowed"
git config --global user.name Maintainer
git config --global user.email dev@example.com

# A fake gh: records its calls; the PR's branch is "feature", based on "main", from the same repository.
cat >"$work/bin/gh" <<EOF2
#!/usr/bin/env bash
echo "gh \$*" >>"$work/calls"
case "\$*" in
  "auth status --hostname "*) [[ "\${FAKE_GH_AUTH:-}" != fail ]] ;;
  "pr view "*) echo "feature main false \${FAKE_PR_STATE:-OPEN}" ;;
  *) echo "unexpected gh \$*" >&2; exit 1 ;;
esac
EOF2
chmod +x "$work/bin/gh"

# make_repo <name> <origin-url>: a bare origin, a clone whose origin URL names owner/repo,
# main with one signed-off commit, and "feature" with one commit that has no sign-off.
make_repo() {
  local name=$1 url=$2
  git init -q --bare "$work/$name.git"
  git clone -q "$work/$name.git" "$work/clone-$name" 2>/dev/null
  (
    cd "$work/clone-$name"
    git config commit.gpgsign true
    git commit -q --allow-empty -s -m base
    git push -q origin main
    git switch -q -c feature
    git commit -q --allow-empty -m "unsigned work"
    git push -q origin feature
    git switch -q main
    # Present the remote under its GitHub name, as a real clone has; fetch still goes to the bare repo.
    git remote set-url origin "$url"
    git config "url.$work/$name.git.insteadOf" "$url"
  )
}
make_repo docs "git@github.com:Example/example-docs.git"
make_repo app "https://github.com/Example/example-app.git"
make_repo ghe "dsvcorp@ghe.example.com:Corp/tool.git"
mkdir -p "$work/home/projects/Example" "$work/elsewhere"
ln -s "$work/clone-docs" "$work/home/projects/Example/example-docs"

run() { # run <dir> <stdin answer> <args...>: run the script in <dir>; the environment is the caller's
  local dir=$1 answer=$2; shift 2
  status=0; : >"$work/calls"
  out="$(cd "$dir" && printf '%s\n' "$answer" | PATH="$work/bin:$PATH" bash "$script" "$@" 2>&1)" || status=$?
}
signed_off() { local repo=$1; git -C "$work/$repo.git" log -1 --format=%B feature | grep -q '^Signed-off-by: Dev <dev@example.com>$'; }

# 1. owner/repo from outside any clone: the clone is found under ~/projects/<owner>/<repo>, and re-signed.
run "$work/elsewhere" yes 7 Example/example-docs
if [[ $status == 0 ]] && grep -q 'gh pr view 7 --repo github.com/Example/example-docs' "$work/calls" && signed_off docs \
   && [[ "$(git -C "$work/docs.git" cat-file -p feature | grep -c '^gpgsig')" == 1 ]]
then ok "owner/repo: finds the clone under ~/projects, signs off and re-signs"; else nok "owner/repo" "status $status: $out"; fi

# 2. Already signed off: nothing to do.
run "$work/elsewhere" yes 7 Example/example-docs
if [[ $status == 0 ]] && grep -q 'every commit on Example/example-docs#7 is signed off' <<<"$out"
then ok "exits quietly when everything is signed off"; else nok "already signed off" "status $status: $out"; fi

# 3. No repository: the clone you stand in, and its origin. Declining changes nothing.
run "$work/clone-app" no 3
if [[ $status != 0 ]] && grep -q 'gh pr view 3 --repo github.com/Example/example-app' "$work/calls" && grep -q 'not certified; nothing changed' <<<"$out" \
   && ! signed_off app
then ok "no repository: uses the current clone; declining changes nothing"; else nok "current clone" "status $status: $out"; fi

# 4. A bare repo name takes its owner from the current clone's origin...
run "$work/clone-app" yes 5 example-docs
if [[ $status == 0 ]] && grep -q 'gh pr view 5 --repo github.com/Example/example-docs' "$work/calls"
then ok "bare repo name: owner from the current clone"; else nok "bare name, owner from clone" "status $status: $out"; fi

# 5. ...or from DCO_ORG; with neither, it is refused.
DCO_ORG=Other run "$work/elsewhere" yes 5 example-docs
if [[ $status != 0 ]] && grep -q 'DCO_CLONE_DIR=<a clone of Other/example-docs>' <<<"$out"
then ok "bare repo name: owner from DCO_ORG"; else nok "bare name, DCO_ORG" "status $status: $out"; fi
run "$work/elsewhere" yes 5 example-docs
if [[ $status != 0 ]] && grep -q 'no owner for example-docs' <<<"$out"
then ok "bare repo name with no owner is refused"; else nok "bare name, no owner" "status $status: $out"; fi

# 6. A clone of another repository is refused, whatever DCO_CLONE_DIR says.
DCO_CLONE_DIR="$work/clone-app" run "$work/elsewhere" yes 7 Example/example-docs
if [[ $status != 0 ]] && grep -q 'is a clone of Example/example-app, not of Example/example-docs' <<<"$out" \
   && ! grep -q 'pr view' "$work/calls"
then ok "refuses a clone of a different repository before asking GitHub anything"; else nok "wrong clone refused" "status $status: $out"; fi

# 7. A directory that is not a clone is refused.
mkdir -p "$work/empty"
DCO_CLONE_DIR="$work/empty" run "$work/elsewhere" yes 7 Example/example-docs
if [[ $status != 0 ]] && grep -q 'is not a clone with an origin remote' <<<"$out"; then ok "refuses a directory that is not a clone"; else nok "non-clone refused" "status $status: $out"; fi

# 7b. A missing clone says whether the owner or the repository was not found.
# (a different owner, not a different letter case: macOS file systems ignore case)
run "$work/elsewhere" yes 7 Nobody/example-docs
if [[ $status != 0 ]] && grep -q 'owner Nobody not found: no folder .*/projects/Nobody (check spelling and letter case)' <<<"$out"
then ok "a missing owner folder is named"; else nok "owner not found" "status $status: $out"; fi
run "$work/elsewhere" yes 7 Example/example-nope
if [[ $status != 0 ]] && grep -q 'repository example-nope not found: no folder .*/projects/Example/example-nope' <<<"$out"
then ok "a missing repository folder is named"; else nok "repository not found" "status $status: $out"; fi
DCO_CLONE_DIR="$work/nope" run "$work/elsewhere" yes 7 Example/example-docs
if [[ $status != 0 ]] && grep -q 'clone not found: DCO_CLONE_DIR is .*/nope, which does not exist' <<<"$out"
then ok "a missing DCO_CLONE_DIR is named"; else nok "DCO_CLONE_DIR not found" "status $status: $out"; fi

# 8. Bad usage, and no repository outside a clone.
run "$work/elsewhere" yes abc
if [[ $status != 0 ]] && grep -q 'usage:' <<<"$out"; then ok "a non-numeric PR is a usage error"; else nok "usage error" "status $status: $out"; fi
run "$work/elsewhere" yes 7
if [[ $status != 0 ]] && grep -q 'not in a clone with an origin remote' <<<"$out"; then ok "no repository outside a clone is refused"; else nok "no repo, no clone" "status $status: $out"; fi

# 9. A pushed branch whose base moved on keeps its fork point: no newer base commits come along.
( cd "$work/clone-app" && git commit -q --allow-empty -s -m "newer main" && git push -q origin main )
fork=$(git -C "$work/app.git" rev-parse main^)
run "$work/clone-app" yes 3
if [[ $status == 0 ]] && signed_off app && [[ "$(git -C "$work/app.git" rev-parse feature^)" == "$fork" ]] \
   && [[ -z "$(git -C "$work/clone-app" worktree list | sed 1d)" ]]
then ok "rebases onto the fork point, not the base's tip; the worktree is gone"; else nok "fork point" "status $status: $out"; fi

# 10. A GitHub Enterprise origin: gh is asked about that host only; DCO_HOST overrides it (ssh aliases).
run "$work/clone-ghe" no 4
if grep -q 'gh auth status --hostname ghe.example.com' "$work/calls" && grep -q 'gh pr view 4 --repo ghe.example.com/Corp/tool' "$work/calls"
then ok "GHE origin: authenticates and queries that host"; else nok "GHE host" "status $status: $out"; fi
DCO_HOST=ghe.other.example run "$work/clone-ghe" no 4
if grep -q 'gh pr view 4 --repo ghe.other.example/Corp/tool' "$work/calls"
then ok "DCO_HOST overrides the host"; else nok "DCO_HOST" "status $status: $out"; fi

# 11. A pull request that is not open is refused.
FAKE_PR_STATE=MERGED run "$work/clone-ghe" yes 4
if [[ $status != 0 ]] && grep -q 'Corp/tool#4 is MERGED' <<<"$out"; then ok "refuses a pull request that is not open"; else nok "not open" "status $status: $out"; fi

# 12. Merge commits on the branch are flattened: their commits are kept and signed, the merges dropped.
(
  cd "$work/clone-ghe" && git switch -q -c side main && git commit -q --allow-empty -m side \
  && git fetch -q origin feature && git switch -q -c f2 origin/feature && git merge -q --no-edit side \
  && git push -q origin f2:feature && git switch -q main
)
tree=$(git -C "$work/ghe.git" rev-parse 'feature^{tree}')
run "$work/clone-ghe" yes 4
if [[ $status == 0 ]] && grep -q 'will be flattened' <<<"$out" \
   && [[ -z "$(git -C "$work/ghe.git" rev-list --merges main..feature)" ]] \
   && [[ "$(git -C "$work/ghe.git" rev-list --count main..feature)" == 2 ]] \
   && [[ "$(git -C "$work/ghe.git" log --format=%B main..feature | grep -c '^Signed-off-by:')" == 2 ]] \
   && [[ "$(git -C "$work/ghe.git" rev-parse 'feature^{tree}')" == "$tree" ]]
then ok "flattens merge commits, signs every commit, and keeps the files"; else nok "flatten merges" "status $status: $out"; fi

# 12b. A merge that resolved a conflict cannot be flattened without changing files: the commits are
# signed in place instead. The merge stays, every commit gets a sign-off, and the files are unchanged.
make_repo clash "git@github.com:Example/clash.git"
(
  cd "$work/clone-clash" && git fetch -q origin feature && git switch -q -c f2 origin/feature \
  && echo one >f && git add f && git commit -q -m "f one" \
  && git switch -q -c side2 main && echo two >f && git add f && git commit -q -m "f two" \
  && git switch -q f2 && { git merge -q --no-edit side2 >/dev/null 2>&1 || true; } \
  && echo three >f && git add f && git commit -q --no-edit && git push -q origin f2:feature && git switch -q main
)
tree=$(git -C "$work/clash.git" rev-parse 'feature^{tree}')
run "$work/clone-clash" yes 6
if [[ $status == 0 ]] && grep -q 'merges stay' <<<"$out" \
   && [[ "$(git -C "$work/clash.git" rev-list --merges main..feature | wc -l | tr -d ' ')" == 1 ]] \
   && [[ "$(git -C "$work/clash.git" rev-list --count main..feature)" == 4 ]] \
   && [[ -z "$(git -C "$work/clash.git" rev-list main..feature | while read -r c; do git -C "$work/clash.git" log -1 --format=%B "$c" | grep -q '^Signed-off-by: Dev <dev@example.com>$' || echo "$c"; done)" ]] \
   && [[ "$(git -C "$work/clash.git" rev-parse 'feature^{tree}')" == "$tree" ]] \
   && [[ "$(git -C "$work/clash.git" log -1 --format=%G? feature)" != N ]] \
   && [[ -z "$(git -C "$work/clone-clash" worktree list | sed 1d)" ]]
then ok "signs in place, keeping the merge and the files, when a merge resolved a conflict"; else nok "conflict merge" "status $status: $out"; fi

# 12c. In place, a signed-off commit before the merge keeps its hash (and its author's signature);
# only the merge that lacks a sign-off is rewritten. The base was merged into the branch, as when
# a pull request is brought up to date after another one merged first.
make_repo late "git@github.com:Example/late.git"
(
  cd "$work/clone-late" && git fetch -q origin feature && git switch -q -c f2 origin/feature \
  && echo mine >f && git add f && git commit -q --amend -s -m "own work" \
  && git push -q -f origin f2:feature \
  && git switch -q main && echo theirs >f && git add f && git commit -q -s -m "theirs" && git push -q origin main \
  && git switch -q f2 && { git merge -q --no-edit main >/dev/null 2>&1 || true; } \
  && echo both >f && git add f && git commit -q --no-edit && git push -q origin f2:feature && git switch -q main
)
own=$(git -C "$work/late.git" rev-parse feature^1)
run "$work/clone-late" yes 8
if [[ $status == 0 ]] && grep -q 'merges stay' <<<"$out" \
   && [[ "$(git -C "$work/late.git" rev-parse feature^1)" == "$own" ]] \
   && [[ "$(git -C "$work/late.git" rev-parse feature^2)" == "$(git -C "$work/late.git" rev-parse main)" ]] \
   && git -C "$work/late.git" log -1 --format=%B feature | grep -q '^Signed-off-by: Dev <dev@example.com>$' \
   && [[ "$(git -C "$work/late.git" show feature:f)" == both ]]
then ok "in place, keeps signed-off commits as they are and signs only the merge"; else nok "base merged in" "status $status: $out"; fi

# 13. Settings from git config: dco.org, dco.projectsDir and dco.host; the environment wins for one run.
git config --global dco.org Example
run "$work/elsewhere" yes 7 example-docs
if [[ $status == 0 ]] && grep -q 'gh pr view 7 --repo github.com/Example/example-docs' "$work/calls"
then ok "dco.org gives a bare repo name its owner"; else nok "dco.org" "status $status: $out"; fi
DCO_ORG=Other run "$work/elsewhere" yes 7 example-docs
if [[ $status != 0 ]] && grep -q 'owner Other not found' <<<"$out" && grep -q 'Other/example-docs' <<<"$out"
then ok "DCO_ORG overrides dco.org for one run"; else nok "DCO_ORG over dco.org" "status $status: $out"; fi
git config --global --unset dco.org
mkdir -p "$work/src/Example"; ln -s "$work/clone-app" "$work/src/Example/example-app"
# shellcheck disable=SC2088  # the ~ is for the script to expand
git config --global dco.projectsDir '~/../src'
run "$work/elsewhere" no 3 Example/example-app
if [[ $status == 0 ]] && grep -q 'gh pr view 3 --repo github.com/Example/example-app' "$work/calls" && grep -q 'Example/example-app#3 is signed off' <<<"$out"
then ok "dco.projectsDir (with ~) is where clones are found"; else nok "dco.projectsDir" "status $status: $out"; fi
git config --global --unset dco.projectsDir
git -C "$work/clone-ghe" config dco.host ghe.alias.example
run "$work/clone-ghe" no 4
if grep -q 'gh pr view 4 --repo ghe.alias.example/Corp/tool' "$work/calls"
then ok "dco.host in the clone's config overrides the origin's host"; else nok "dco.host" "status $status: $out"; fi
git -C "$work/clone-ghe" config --unset dco.host

# 14. --check: ready in a good clone; not ready (non-zero) when signing is off or gh is not logged in.
run "$work/clone-app" "" --check
if [[ $status == 0 ]] && grep -q '^repository       Example/example-app$' <<<"$out" && grep -q '^ok   gh authenticated to github.com$' <<<"$out" \
   && grep -q '^ok   ready$' <<<"$out" && ! grep -q 'pr view' "$work/calls"
then ok "--check passes in a good clone and asks GitHub nothing about pull requests"; else nok "--check ready" "status $status: $out"; fi
git -C "$work/clone-app" config commit.gpgsign false
run "$work/clone-app" "" --check
if [[ $status != 0 ]] && grep -q '^FAIL commit signing is not enabled' <<<"$out" && grep -q '^not ready$' <<<"$out"
then ok "--check fails when commit signing is off"; else nok "--check gpgsign" "status $status: $out"; fi
git -C "$work/clone-app" config commit.gpgsign true
FAKE_GH_AUTH=fail run "$work/elsewhere" "" --check
if [[ $status != 0 ]] && grep -q '^FAIL gh is not authenticated to github.com' <<<"$out"
then ok "--check outside a clone checks the gh login only, and fails without one"; else nok "--check gh" "status $status: $out"; fi

# 15. -h prints the header without the SPDX line; git finds the script as `git dco-signoff`.
run "$work/elsewhere" "" -h
if [[ $status == 0 ]] && grep -q '^Usage: git dco <pr-number>' <<<"$out" && ! grep -q SPDX <<<"$out" && grep -q '^  dco.projectsDir' <<<"$out"
then ok "-h prints the usage header, without SPDX"; else nok "-h" "status $status: $out"; fi
cp "$script" "$work/bin/git-dco-signoff"
status=0; out="$(cd "$work/clone-app" && PATH="$work/bin:$PATH" git dco-signoff --check 2>&1)" || status=$?
if [[ $status == 0 ]] && grep -q '^ok   ready$' <<<"$out"
then ok "git dco-signoff runs the script from PATH"; else nok "git subcommand" "status $status: $out"; fi

echo "$pass passed, $fail failed"
[[ $fail -eq 0 ]]
