---
name: agentmemoryloop-start
description: Start the agentmemoryloop agent, which keeps claiming the current repository's pending AgentMemory actions, unless one already runs. For each action it starts a fresh poteto-mode subagent that does the work, commits, opens a pull request, merges it, and ends. Use for /fidstack:agentmemoryloop-start, and whenever the user wants AgentMemory actions or a task queue worked off automatically in the background.
compatibility: Needs the fidstack Claude Code plugin (its agentmemoryloop skill and agent), the pstack plugin (poteto-mode), and the GitHub CLI with push and merge rights.
---

# Start the AgentMemory loop

Read [../agentmemoryloop/SKILL.md](../agentmemoryloop/SKILL.md) first. It defines SCRIPT and how the loop works.

A repository runs at most one agentmemoryloop agent. Start one only when none runs.

1. Check these, and stop with the reason if one fails:
   - `gh repo view --json nameWithOwner` succeeds. Action agents open and merge pull requests in that repository.
   - `ListAgents` shows no running `fidstack:agentmemoryloop` agent. If one runs, the loop already runs in this session. Report the output of `ruby SCRIPT status`, and start nothing.
2. Run `ruby SCRIPT start`. Add `--project NAME` for each AgentMemory project that the user names.
   - Exit 5: the loop runs in another open Claude Code session. Report the script's message, and start nothing. Add `--force` only when the user confirms that no agentmemoryloop agent runs in that session.
   - Exit 0: continue. If an earlier run was still recorded, its agent has ended. The script replaced that run and printed each action it returned to the queue.
3. Start the agent with the Agent tool:
   - subagent_type: `fidstack:agentmemoryloop`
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
4. Report to the user:
   - the queue from the script's output, in the order the agent takes it
   - the run that the script replaced, and each action it returned to the queue, if any
   - how an action ends, the actions that the loop skips, and the commands that queue work and end the loop, from [How the loop works](../agentmemoryloop/SKILL.md#how-the-loop-works)
