---
name: commit-changes
description: Commit every change in the current GitHub repository, open a pull request, wait for its CI checks, and merge it. Use for /commit-changes, and when the user asks to commit their changes, open a PR, and merge it in one go.
compatibility: Needs git, and the GitHub CLI (gh) logged in with push and merge rights on the repository. Inside Conductor, it also uses Conductor's control tools when they are available.
---

# Commit changes

Ship the working tree as a merged pull request. This skill merges without a human review, so run it only when the user asks for it.

DEFAULT, BRANCH, NUMBER, URL, and SHA are values that you find in the steps below.

Run `printenv CONDUCTOR_WORKSPACE_PATH` first. If it prints a path, you run inside a Conductor workspace, and steps 4, 7, and 8 say what changes.

## 1. Check that there is something to ship

1. Run `gh repo view --json nameWithOwner,defaultBranchRef`. If it fails, stop and show the error. DEFAULT is `defaultBranchRef.name`.
2. Run `git fetch origin`, then `git status --porcelain` and `git log --oneline origin/DEFAULT..HEAD`.
3. If `git status --porcelain` and `git log` both print nothing, stop and tell the user that there is nothing to ship.

## 2. Pick the branch

Run `git branch --show-current`. If it prints DEFAULT or nothing, run `git switch -c BRANCH` with a name that comes from the change, such as `docs/readme-skills-table`. Otherwise, BRANCH is the current branch.

## 3. Commit

1. Read `git status`, `git diff HEAD`, and each untracked file.
2. Skip each file that looks like a secret:
   - `.env` and `.env.*`, but not templates such as `.env.example`
   - `credentials.json`
   - private keys, such as `*.pem` and `id_rsa`
   - `.claude/settings.local.json`
   - any file whose content holds a token, a password, or a private key
3. If a commit that step 1 listed already adds such a file, stop and tell the user, because the push would publish it.
4. Run `git add -A`, then `git restore --staged FILE` for each skipped file.
5. If nothing is staged, skip the commit. If step 1 also found no commits, stop and name the skipped files.
6. Commit with `git commit -F -` and a heredoc. Write a `type(scope): subject` line, then a body that says why the change is needed. End the message with the attribution lines that your runtime asks for.
7. If a hook fails, fix the cause and commit again. Never pass `--no-verify`.

## 4. Push and open the pull request

1. Run `git push -u origin BRANCH`. If the remote branch has commits that you lack, run `git pull --rebase origin BRANCH` and push again. Never force-push.
2. Run `gh pr view --json number,url,state,isDraft`. If `state` is `OPEN`, reuse that pull request. If `isDraft` is true, run `gh pr ready NUMBER`, because GitHub does not merge a draft.
3. Otherwise, run `gh pr create --base DEFAULT --title TITLE --body BODY`. Use the commit subject as TITLE. Give BODY a `## Summary` and a `## Test plan`. The command prints URL, and NUMBER is its last part.
4. Inside Conductor, call Conductor's `LinkPullRequest` with URL and a new UUID as `id`, so that the workspace shows the pull request. If you retry, reuse the UUID. Linking a pull request that the workspace already has is safe. Skip this item if the tool is not available, even as a deferred tool.

## 5. Wait for CI

1. Checks take a few seconds to appear after a push. If the repository has CI config, such as `.github/workflows` or `.circleci`, wait up to a minute for them:

   ```sh
   for i in 1 2 3 4 5 6; do gh pr checks NUMBER 2>&1 | grep -q 'no checks reported' || break; sleep 10; done
   ```

2. Run `gh pr checks NUMBER --watch`. CI can run for many minutes, so give the command a long timeout or run it in the background.
   - Exit 0 means every check passed.
   - `no checks reported` means the pull request has no CI.
   - Any other failure means a check failed.
3. For each failed check, run `gh pr checks NUMBER --json name,bucket,link`. RUN is the number after `/runs/` in its link. Read the log with `gh run view RUN --log-failed`.
4. If this change caused the failure, fix it, commit, push, and go back to item 2. A check that also fails on DEFAULT is unrelated.
5. If the failure is unrelated, or still fails after three fixes, stop without merging. Report the check, its link, and URL.

## 6. Merge

1. Run `gh pr view NUMBER --json headRefOid -q .headRefOid` to get SHA. If SHA is not `git rev-parse HEAD`, someone else pushed to the branch. Stop and report URL.
2. Run `gh pr merge NUMBER --squash --match-head-commit SHA`. If the repository refuses squash merges, use `--merge`. If it refuses that too, use `--rebase`.
3. Never pass `--admin`, because it bypasses branch protection. If a required review or another rule blocks the merge, stop and report URL.

## 7. Confirm and clean up

1. Run `gh pr view NUMBER --json state -q .state`. Continue only when it prints `MERGED`. Otherwise, stop and report URL.
2. Run `git push origin --delete BRANCH`. If the remote already deleted the branch, go on. Do this inside Conductor too, because Conductor never deletes the remote branch.
3. Inside Conductor, stay on BRANCH and keep it. Conductor shows the pull request of the branch that the workspace has checked out, and archiving the workspace removes the worktree. Then call Conductor's `WhoAmI`. If its `workspace.statusSource` is not `derived`, someone set the status by hand, so call `SetWorkspaceStatus` with `workspace.id` and status `null`. The status then follows the merged pull request and shows done. Skip the calls if the tools are not available.
4. Outside Conductor, run `git switch DEFAULT`, then `git pull --ff-only`. If the switch fails, for example because DEFAULT is checked out in another worktree, stay on BRANCH and say so.
5. If the switch worked, run `git branch -D BRANCH`. Use `-D`, because git does not see a squashed branch as merged.

## 8. Report

Tell the user:

- URL.
- The merge commit, from `gh pr view NUMBER --json mergeCommit -q .mergeCommit.oid`.
- Each check and its result, or that the repository has no CI.
- The files that you skipped as secrets.
- Any cleanup from step 7 that did not happen. Inside Conductor, staying on BRANCH is the plan, not a failure.
- Inside Conductor, any `LinkPullRequest` or `SetWorkspaceStatus` call that failed.
