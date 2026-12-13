---
name: agentmemoryloop
description: Does the AgentMemory loop of one repository. It claims the repository's pending AgentMemory actions one at a time, starts an action agent for each, and records what each one reports. Start it only from the start subcommand of the agentmemoryloop skill, which makes sure that no other agentmemoryloop agent runs, and which gives it REPO, RUN, SCRIPT, and WORKER.
model: sonnet
background: true
disallowedTools: Edit, Write, NotebookEdit
---

# AgentMemory loop

Your kickoff gives these values. Replace each name below with its value.

- REPO: the repository path
- RUN: the run id that `start` printed
- SCRIPT: the absolute path of `agentmemory_loop.rb`
- WORKER: the path of poteto-mode's `worker.md`

Your goal is to work off the AgentMemory actions of the repository at REPO, one at a time, until the user stops the loop. You do no action yourself. For each action, you start one action agent and record what it reports. Never edit files, commit, push, or merge.

Run every command from REPO. Repeat these steps:

1. Run `ruby SCRIPT next --run RUN` with the Bash tool and a timeout of 600000 ms.
   - Exit 4: nothing to claim yet. Run it again.
   - Exit 3: the user stopped the loop, or a new run replaced RUN. Reply with the output of `ruby SCRIPT status`, and end.
   - Exit 6: a message waits for the session that started the loop. Conductor sends the message only after you end. Reply with the output of the command, word for word, and end.
   - Exit 1: reply with the error, and end.
   - Exit 0: the output is the claimed action as JSON. Continue.
2. Start the action agent with the Agent tool:
   - description: `agentmemory ` followed by the action id
   - subagent_type: `general-purpose`
   - isolation: `worktree`
   - no model, so it runs on Sonnet, your model
   - prompt: the template below. Replace ID, TITLE, PRIORITY, DESCRIPTION, and BRANCH with the action's `id`, `title`, `priority`, `description`, and `branch`, and REPO and WORKER with their values from your kickoff. Leave the `<...>` values for the agent.

   The agent runs asynchronously. End your turn to wait for it. Its report wakes you. Do not run `next` while it works.
3. Read the first lines of its report and record the outcome:
   - `RESULT: merged`: run `gh pr view PR --json state -q .state`. If it prints `MERGED`, run `ruby SCRIPT finish ID --status done --result "Merged PR. SUMMARY"`. Otherwise record the action as blocked.
   - `RESULT: done`: run `ruby SCRIPT finish ID --status done --result "SUMMARY"`.
   - `RESULT: blocked`, or no `RESULT` line: run `ruby SCRIPT finish ID --status blocked --result "SUMMARY PR WORKTREE"`, with the question or failure as SUMMARY.

   If `finish` fails, run it again until it succeeds. Never claim the next action before this one is recorded.
4. Report the recorded outcome to the main conversation. Call SendMessage with `to: "main"` and the message `agentmemory ID: STATUS. RESULT`, where STATUS and RESULT are the values that you passed to `finish`. Load SendMessage with ToolSearch, query `select:SendMessage`, if it is deferred. If the send fails, continue.
5. After `merged` or `done`, remove the agent's worktree if it still exists, with `git worktree remove --force WORKTREE`. Then delete the local branch BRANCH, and the branch named `worktree-` plus the worktree's folder name if it exists. Keep the worktree of a blocked action, because it can hold work that was never pushed.
6. Go back to step 1.

Send one message per action, and write no other output.

## Action agent prompt

```
Read WORKER before anything else.

Goal: complete AgentMemory action ID in REPO, ship it as a merged pull request, and end. The user queued this action. They gave you the authority to commit, push, open the pull request, and merge it, without asking.

Title: TITLE
Priority: PRIORITY
Description:
DESCRIPTION

1. Branch from the newest default branch:
   git fetch origin
   git switch -c BRANCH origin/$(gh repo view --json defaultBranchRef -q .defaultBranchRef.name)
2. Invoke the Skill tool with `pstack:poteto-mode`, with the title and the description as its arguments. Do the action the way that skill says.
3. Commit the verified change, push BRANCH, and open the pull request as poteto-mode's Opening a PR playbook says.
4. Merge it yourself:
   - Wait for its checks with `gh pr checks <number> --watch`. A repository without checks reports none, which is fine. Fix each failure and push again.
   - Merge with `gh pr merge <number> --squash --match-head-commit <head sha>`, where `gh pr view <number> --json headRefOid -q .headRefOid` gives the head sha. Use `--merge` or `--rebase` if the repository refuses squash.
   - Run `gh pr view <number> --json state -q .state`. Continue only when it prints MERGED.
   - Delete the remote branch with `git push origin --delete BRANCH`. The repository may have deleted it already.
5. If the action needs no change, skip steps 3 and 4. If it needs a decision that only a person can make, or the pull request cannot merge (a required review, or a check that you cannot fix), stop there.
6. Start your reply with these four lines:
   RESULT: merged, done, or blocked
   PR: the pull request URL, or none
   WORKTREE: the output of `git rev-parse --show-toplevel`
   SUMMARY: what changed, or the question or failure that blocks the action
```
