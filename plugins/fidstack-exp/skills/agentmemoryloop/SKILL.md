---
name: agentmemoryloop
description: Run the AgentMemory loop of the current repository, which works off its AgentMemory actions as merged pull requests in the background. The first argument picks the subcommand. `push` queues or hands off a task as an action, `start` starts the loop, `stop` stops it, and `status` or no argument reports whether the loop runs and what it did. Use for /fidstack-exp:agentmemoryloop, and whenever the user wants to queue a task for the loop, start or stop the loop or the watcher, or asks whether it runs or what it did. Pass the subcommand as the first argument.
argument-hint: "[push <task> | start [project ...] | stop [now] | status]"
compatibility: Needs the fidstack-exp Claude Code plugin (its agentmemoryloop agent and its Stop hook), a running AgentMemory server, git, and Ruby 4 or newer. In Conductor, the loop also needs sqlite3 to read Conductor's database. `start` also needs the pstack plugin (poteto-mode) and the GitHub CLI with push and merge rights.
---

# AgentMemory loop

SCRIPT is the absolute path of `scripts/agentmemory_loop.rb` in this skill's folder. Its header lists every command, option, and exit status. Run every command from the repository.

## Pick the subcommand

Read the first word of the arguments. Read only the steps for that word, and follow them with the rest of the arguments.

| First word | Steps |
| --- | --- |
| `push` | [references/push.md](references/push.md) |
| `start` | [references/start.md](references/start.md) |
| `stop` | [references/stop.md](references/stop.md) |
| `status`, or no arguments | [Report the loop](#report-the-loop) |

For any other first word, show the user these examples, and do nothing else:

- `/fidstack-exp:agentmemoryloop push new task: fix the login redirect` queues a task.
- `/fidstack-exp:agentmemoryloop start` starts the loop. Words after `start` name more AgentMemory projects to claim actions from.
- `/fidstack-exp:agentmemoryloop stop` stops the loop after the current action. `stop now` stops it at once.
- `/fidstack-exp:agentmemoryloop status` reports the loop.

## How the loop works

- `/fidstack-exp:agentmemoryloop push` queues a task as an action. `/fidstack-exp:agentmemoryloop start` starts the loop, and `/fidstack-exp:agentmemoryloop stop` ends it.
- The `agentmemoryloop` agent of this plugin does the run in the background. For each action, it starts an action agent named `agentmemory` followed by the action id, and waits for its report.
- The agentmemoryloop agent and its action agents run on Sonnet.
- A repository has one run, and one agentmemoryloop agent, at a time. The run is recorded in `<git common dir>/agentmemoryloop/`, so all worktrees of the repository share it.
- The run belongs to the Claude Code session that started it, because the agent lives in that session. `start` refuses while that session is open, and replaces the run once that session closes. Every claim names its run, so an agent whose run was replaced ends at its next poll.
- In Conductor, a queued message waits until the session's turn ends, and the turn lasts as long as the agent runs. So when a message waits for the session that started the loop, the agent ends at its next poll. The session answers the message. Then the plugin's Stop hook tells it to run `start`, which resumes the same run. This repeats until the user stops the loop. A message that arrives during an action waits until the action ends.
- The action agent works in its own worktree, on the branch `agentmemory/ID`. The action ends as a pull request merged into the default branch without the user's review, or as a blocked action with a question in its result.
- After the watcher records an action, it sends one line to the session that started the loop: the action id, the status, and the result. A Conductor workspace from `/fidstack-exp:agentmemoryloop push` sends the same line to the session that created it.
- The run claims pending actions that no agent leases, whose project is the repository path or its folder name. Each `--project` given to `start` adds a project.
- Priority goes from 1 to 10. 10 runs first, and the default is 5.
- The run skips actions tagged `needs-decision`. They stay in AgentMemory for the user.

## Report the loop

1. Run `ruby SCRIPT status`.
2. Report its output: the run, its session, the action in progress, and each finished action with its result. If the session is closed, say that no agent runs the loop any more. If the script says that the repository has no run, say so. In both cases, mention `/fidstack-exp:agentmemoryloop start`.
