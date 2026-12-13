---
name: agentmemoryloop
description: Report the run, the current action, and the finished actions of the AgentMemory loop in the current repository. This skill also contains the script and the rules that the agentmemoryloop-push, agentmemoryloop-start, and agentmemoryloop-stop skills share. Use for /fidstack:agentmemoryloop, and whenever the user asks whether the AgentMemory loop runs or what it did.
compatibility: Needs the fidstack Claude Code plugin, a running AgentMemory server, git, and Ruby 4 or newer.
---

# AgentMemory loop

SCRIPT is the absolute path of `scripts/agentmemory_loop.rb` in this skill's folder. Its header lists every command, option, and exit status. Run every command from the repository.

## How the loop works

- `/fidstack:agentmemoryloop-push` queues a task as an action. `/fidstack:agentmemoryloop-start` starts the loop, and `/fidstack:agentmemoryloop-stop` ends it.
- The `agentmemoryloop` agent of this plugin does the run in the background. For each action, it starts an action agent named `agentmemory` followed by the action id, and waits for its report.
- The agentmemoryloop agent and its action agents run on Sonnet.
- A repository has one run, and one agentmemoryloop agent, at a time. The run is recorded in `<git common dir>/agentmemoryloop/`, so all worktrees of the repository share it.
- The run belongs to the Claude Code session that started it, because the agent lives in that session. `start` refuses while that session is open, and replaces the run once that session closes. Every claim names its run, so an agent whose run was replaced ends at its next poll.
- The action agent works in its own worktree, on the branch `agentmemory/ID`. The action ends as a pull request merged into the default branch without the user's review, or as a blocked action with a question in its result.
- After the watcher records an action, it sends one line to the session that started the loop: the action id, the status, and the result. A Conductor workspace from `/fidstack:agentmemoryloop-push` sends the same line to the session that created it.
- The run claims pending actions that no agent leases, whose project is the repository path or its folder name. Each `--project` given to `start` adds a project.
- Priority goes from 1 to 10. 10 runs first, and the default is 5.
- The run skips actions tagged `needs-decision`. They stay in AgentMemory for the user.

## Report the loop

Do this when the user invokes `/fidstack:agentmemoryloop` itself.

1. Run `ruby SCRIPT status`.
2. Report its output: the run, its session, the action in progress, and each finished action with its result. If the session is closed, say that no agent runs the loop any more. If the script says that the repository has no run, say so. In both cases, mention `/fidstack:agentmemoryloop-start`.
