# fidstack-exp

## Run the AgentMemory loop

The AgentMemory loop works on the repository's AgentMemory actions in the background. An AgentMemory action is a task stored in an AgentMemory server. Each action ends as a pull request merged into the default branch without your review, or as a blocked action with a question for you.

The loop needs all of these:

- Claude Code with the `fidstack-exp` plugin and the pstack plugin
- a running AgentMemory server
- git, Ruby 4 or newer, and the GitHub CLI (`gh`) with push and merge rights on the repository
- `sqlite3`, when you run the loop inside Conductor

Control the loop with the `/fidstack-exp:agentmemoryloop` skill:

- To queue a task as an action, run `/fidstack-exp:agentmemoryloop push <task>`. Inside Conductor, `push` starts a Conductor workspace for the task instead.
- To start the loop, run `/fidstack-exp:agentmemoryloop start`. To also take actions from other AgentMemory projects, add their names after `start`.
- To stop the loop after the current action, run `/fidstack-exp:agentmemoryloop stop`.
- To stop the loop immediately, run `/fidstack-exp:agentmemoryloop stop now`. The interrupted action goes back to the queue.
- To see whether the loop runs and which actions it finished, run `/fidstack-exp:agentmemoryloop status`, or `/fidstack-exp:agentmemoryloop` alone.

A repository has one loop at a time.

For details, see [How the loop works](skills/agentmemoryloop/SKILL.md#how-the-loop-works).
