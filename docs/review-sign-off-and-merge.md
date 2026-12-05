# Review, sign off and merge

**Goal:** a pull request that you have read, that carries your sign-off on every commit, and that is merged with green checks.

This routine is for a repository where an agent or a bot opens pull requests and reviews them. It never adds your sign-off and never merges. You certify and merge.

## Steps

1. Find the pull request:

   ```sh
   gh pr list --repo <owner>/<repo>
   gh pr view <n> --repo <owner>/<repo>
   ```

2. Read it. At least:

   - [ ] The description: what changed, and the proof that it works.
   - [ ] The diff, for behaviour and tests, not only formatting (`gh pr diff <n> --repo ...`).
   - [ ] The checks: `gh pr checks <n> --repo ...`.

3. If something is wrong, **get it fixed before you sign off.** Sign-off rewrites the branch (next step). Any commit pushed on top of the old branch is then rejected as a non-fast-forward.

4. Sign off:

   ```sh
   dco-signoff <n>                     # in a clone of the repository
   dco-signoff <n> <owner>/<repo>      # from anywhere; the clone is ~/projects/<owner>/<repo>
   ```

   The script lists every commit of the pull request that lacks a `Signed-off-by:` line and asks for an explicit `yes`. It then rebases the branch with `--signoff` onto the commit where it left its base, which re-signs the commits with your local key, and force-pushes with a lease. It works in a temporary worktree, so your clone is untouched.

   Because it rebases, the branch on GitHub gets **new commit hashes**, so reset or `git pull --rebase` any local copy. It does not take in newer commits of the base branch.

5. Wait for the checks to run again, then look:

   ```sh
   gh pr checks <n> --repo <owner>/<repo>
   ```

6. Merge on GitHub.

## If the `dco` check fails

Your sign-off is missing on one or more commits. Run `dco-signoff <n>` again. It lists the commits that lack it before it changes anything.

## When your push is rejected

If `git push` says non-fast-forward after a sign-off, the branch on GitHub was rewritten. Do not force-push. Fetch the branch, put your new commit on top, and push:

```sh
git fetch origin <branch>
git rebase --onto origin/<branch> <the last commit of your old branch>
git push origin <branch>
```

Then run `dco-signoff <n>` again, because the new commit has no sign-off.
