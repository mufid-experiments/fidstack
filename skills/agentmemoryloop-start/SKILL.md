---
name: agentmemoryloop-start
description: Start agentmemory-watch, a background subagent that keeps claiming the current repository's pending AgentMemory actions. For each action it starts a fresh poteto-mode subagent that does the work, commits, opens a pull request, merges it, and ends. Use for /agentmemoryloop-start, and whenever the user wants AgentMemory actions or a task queue worked off automatically in the background. /agentmemoryloop-push queues work, and /agentmemoryloop-stop ends the loop.
compatibility: Needs Claude Code subagents, the pstack plugin (poteto-mode), a running AgentMemory server, git, the GitHub CLI with push and merge rights, and Ruby 4 or newer.
---

# Start the AgentMemory loop

SCRIPT is the absolute path of `scripts/agentmemory_loop.rb` in this skill's folder. Run every command from the repository.

1. Check these, and stop with the reason if one fails:
   - `gh repo view --json nameWithOwner` succeeds. Action agents open and merge pull requests in that repository.
   - `ListAgents` shows no `agentmemory-watch` in this session. If it does, tell the user that the loop already runs.
2. Run `ruby SCRIPT start`. Add `--project NAME` for each AgentMemory project that the user names. Without it, the run watches the actions whose project is the repository path or its folder name.

   If the script reports a recorded run, that run belongs to a closed session or to another open one. Run `ruby SCRIPT start --force`, and tell the user which action it returned to the queue. The repository has one run at a time.
3. Start the watcher with the Agent tool:
   - description: `agentmemory-watch`
   - subagent_type: `general-purpose`
   - run_in_background: true
   - no model, so it runs on this session's model
   - prompt: the text of [references/watcher.md](references/watcher.md), with REPO replaced by the repository path, SCRIPT by the script's absolute path, and WORKER by the path on the script's `worker` line
4. Report to the user:
   - the queue from the script's output, in the order the watcher takes it
   - that each action ends as a pull request merged into the default branch, without their review, or as a blocked action with a question in its result
   - that actions tagged `needs-decision` stay in AgentMemory for them
   - that `/agentmemoryloop-push` queues work and `/agentmemoryloop-stop` ends the loop
