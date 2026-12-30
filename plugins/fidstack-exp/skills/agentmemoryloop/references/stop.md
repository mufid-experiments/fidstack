# Stop the AgentMemory loop

## Stop after the current action

This is the default.

1. Run `ruby SCRIPT stop`. The agentmemoryloop agent reads the request at its next poll.
   - If the agent had ended for a message, no agent runs, and the run is over at once.
   - If the output says `idle`, the agent ends within 15 seconds.
   - Otherwise it ends after its action agent reports, which can take as long as the action does.
2. Report the output: the actions that this run finished, each with its pull request or question, and the action still in progress.

## Stop now

Do this only when the user asks to stop at once, for example with `/fidstack-exp:agentmemoryloop stop now`.

1. Find the `fidstack-exp:agentmemoryloop` agent, and every agent whose name starts with `agentmemory act_`, with `ListAgents`. Stop each one with `TaskStop`, and confirm that it stopped.
2. Run `ruby SCRIPT stop --release`. It returns the interrupted action to the queue, and ends the run.
3. Report what the stop interrupted:
   - the action
   - its worktree, from `git worktree list`
   - any pull request it opened, from `gh pr list --head agentmemory/ID`

   Leave all three for the user.
