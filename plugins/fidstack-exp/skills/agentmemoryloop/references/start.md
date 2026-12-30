# Start the AgentMemory loop

A repository runs at most one agentmemoryloop agent. Start one only when none runs.

1. Check these, and stop with the reason if one fails:
   - `gh repo view --json nameWithOwner` succeeds. Action agents open and merge pull requests in that repository.
   - `ListAgents` shows no running `fidstack-exp:agentmemoryloop` agent. If one runs, the loop already runs in this session. Report the output of `ruby SCRIPT status`, and start nothing.
2. Run `ruby SCRIPT start`. Add `--project NAME` for each word after `start`, and for each other AgentMemory project that the user names.
   - Exit 5: the loop runs in another open Claude Code session. Report the script's message, and start nothing. Add `--force` only when the user confirms that no agentmemoryloop agent runs in that session.
   - Exit 6: a message waits for this session, and Conductor sends it only after this turn ends. Start no agent. Tell the user in one line that the loop starts after the message, and end your turn. The plugin's Stop hook asks for `start` again after you answer the message.
   - Exit 0: continue. If an earlier run was still recorded, its agent has ended. If that agent ended for a message, the first line says `resumed run`, and the run goes on with its finished actions. Otherwise the script replaced that run and printed each action it returned to the queue.
3. Start the agent with the Agent tool:
   - subagent_type: `fidstack-exp:agentmemoryloop`
   - description: `agentmemoryloop`
   - run_in_background: true, if the Agent tool has that parameter
   - no model, so it runs on Sonnet, the model in its definition
   - prompt: the text below, with REPO replaced by the repository path, RUN by the run id on the script's `run` line, SCRIPT by the script's absolute path, and WORKER by the path on the script's `worker` line

     ```
     Read WORKER before anything else.

     REPO: REPO
     RUN: RUN
     SCRIPT: SCRIPT
     WORKER: WORKER
     ```
4. If the script resumed a run, tell the user in one line that the loop runs again, with the size of its queue. Otherwise report to the user:
   - the queue from the script's output, in the order the agent takes it
   - the run that the script replaced, and each action it returned to the queue, if any
   - how an action ends, the actions that the loop skips, and the commands that queue work and end the loop, from [How the loop works](../SKILL.md#how-the-loop-works)
