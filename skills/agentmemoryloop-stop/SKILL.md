---
name: agentmemoryloop-stop
description: Stop the agentmemory-watch loop that /agentmemoryloop-start began in the current repository, and report what it finished. Use for /agentmemoryloop-stop, and whenever the user wants the AgentMemory loop, the watcher, or background action processing to stop.
compatibility: Needs the agentmemoryloop-start skill installed in the same skills folder, and Ruby 4 or newer.
---

# Stop the AgentMemory loop

SCRIPT is `../agentmemoryloop-start/scripts/agentmemory_loop.rb` from this skill's folder. Run it from the repository.

## Stop after the current action

This is the default.

1. Run `ruby SCRIPT stop`. The watcher reads the request at its next poll.
   - If the output says `idle`, the watcher ends within 15 seconds.
   - Otherwise it ends after its action agent reports, which can take as long as the action does.
2. Report the output: the actions that this run finished, each with its pull request or question, and the action still in progress.

## Stop now

Do this only when the user asks to stop at once, for example with `/agentmemoryloop-stop now`.

1. Find `agentmemory-watch`, and every agent whose name starts with `agentmemory act_`, with `ListAgents`. Stop each one with `TaskStop`, and confirm that it stopped.
2. Run `ruby SCRIPT stop --release`. It returns the interrupted action to the queue.
3. Report what the stop interrupted:
   - the action
   - its worktree, from `git worktree list`
   - any pull request it opened, from `gh pr list --head agentmemory/ID`

   Leave all three for the user.
