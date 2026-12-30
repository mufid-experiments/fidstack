# fidstack-exp

## Run the AgentMemory loop

The AgentMemory loop works on the repository's AgentMemory actions in the background. An AgentMemory action is a task stored in an AgentMemory server. The loop takes the pending actions one at a time. Each action ends as a pull request merged into the default branch without your review, or as a blocked action with a question for you.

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

A repository has one loop at a time. If the loop already runs in this session or in another open Claude Code session, `start` does nothing. After that session closes, `start` starts a new loop, and returns any action that the closed session left unfinished to the queue.

Inside Conductor, the loop pauses while a message waits for its session. After the session answers the message, the plugin's Stop hook (`hooks/hooks.json`) starts the loop again. For the details, see [How the loop works](skills/agentmemoryloop/SKILL.md#how-the-loop-works).
