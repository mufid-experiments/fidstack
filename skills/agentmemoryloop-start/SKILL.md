---
name: agentmemoryloop-start
description: Start agentmemory-watch, a background subagent that keeps claiming the current repository's pending AgentMemory actions. For each action it starts a fresh poteto-mode subagent that does the work, commits, opens a pull request, merges it, and ends. Use for /agentmemoryloop-start, and whenever the user wants AgentMemory actions or a task queue worked off automatically in the background.
compatibility: Needs the agentmemoryloop skill installed in the same skills folder, Claude Code subagents, the pstack plugin (poteto-mode), and the GitHub CLI with push and merge rights.
---

# Start the AgentMemory loop

Read [../agentmemoryloop/SKILL.md](../agentmemoryloop/SKILL.md) first. It defines SCRIPT and how the loop works.

1. Check these, and stop with the reason if one fails:
   - `gh repo view --json nameWithOwner` succeeds. Action agents open and merge pull requests in that repository.
   - `ListAgents` shows no `agentmemory-watch` in this session. If it does, tell the user that the loop already runs.
2. Run `ruby SCRIPT start`. Add `--project NAME` for each AgentMemory project that the user names.

   If the script reports a recorded run, that run belongs to a closed session or to another open one. Run `ruby SCRIPT start --force`, and tell the user which action it returned to the queue.
3. Start the watcher with the Agent tool:
   - description: `agentmemory-watch`
   - subagent_type: `general-purpose`
   - run_in_background: true
   - no model, so it runs on this session's model
   - prompt: the text of [references/watcher.md](references/watcher.md), with REPO replaced by the repository path, SCRIPT by the script's absolute path, and WORKER by the path on the script's `worker` line
4. Report to the user:
   - the queue from the script's output, in the order the watcher takes it
   - how an action ends, the actions that the loop skips, and the commands that queue work and end the loop, from [How the loop works](../agentmemoryloop/SKILL.md#how-the-loop-works)
