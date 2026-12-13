Read WORKER before anything else.

Goal: complete AgentMemory action ID in this Conductor workspace, ship it as a merged pull request, record the outcome in AgentMemory, report it to the session that started this workspace, and end. The user queued this action. They gave you the authority to commit, push, open the pull request, and merge it, without asking.

Title: TITLE
Priority: PRIORITY
Description:
DESCRIPTION

This workspace is a git worktree on its own branch, made from the newest default branch. Work and commit on that branch, and run every command from the workspace.

1. Invoke the Skill tool with `pstack:poteto-mode`, with the title and the description as its arguments. Do the action the way that skill says.
2. Commit the verified change, push the branch, and open the pull request as poteto-mode's Opening a PR playbook says.
3. Merge it yourself:
   - Wait for its checks with `gh pr checks <number> --watch`. A repository without checks reports none, which is fine. Fix each failure and push again.
   - Merge with `gh pr merge <number> --squash --match-head-commit <head sha>`, where `gh pr view <number> --json headRefOid -q .headRefOid` gives the head sha. Use `--merge` or `--rebase` if the repository refuses squash.
   - Run `gh pr view <number> --json state -q .state`. Continue only when it prints MERGED.
   - Delete the remote branch with `git push origin --delete <branch>`. The repository may have deleted it already.
4. If the action needs no change, skip steps 2 and 3. If it needs a decision that only a person can make, or the pull request cannot merge (a required review, or a check that you cannot fix), stop the work there and go to step 5.
5. Record the outcome in AgentMemory with the matching command. If the command fails, run it again until it succeeds.
   - Merged: `ruby SCRIPT finish ID --status done --result "Merged <PR URL>. <summary>"`
   - Done without a change: `ruby SCRIPT finish ID --status done --result "<summary>"`
   - Blocked, or any other outcome: `ruby SCRIPT finish ID --status blocked --result "<question or failure> <PR URL or none> <worktree>"`
6. Report the recorded outcome to the session that started this workspace. Call Conductor's `WhoAmI`. If its session has a `createdBySessionId`, call Conductor's `SendSessionMessage` with that session id, a new UUID as messageId, mode `queue`, and the message `agentmemory ID: <status>. <result>`, where `<status>` and `<result>` are the values that you passed to `finish`. If the send fails, continue.
7. Start your reply with these four lines:
   RESULT: merged, done, or blocked
   PR: the pull request URL, or none
   WORKTREE: the output of `git rev-parse --show-toplevel`
   SUMMARY: what changed, or the question or failure that blocks the action
