# fidstack

This repository is a Claude Code plugin marketplace with one plugin, `fidstack`. The plugin has skills and two agents. The `agentmemoryloop` agent runs the [AgentMemory loop](#run-the-agentmemory-loop). The `draw` agent draws the pictures for the `draw` skill.

## Install the plugin

1. Add the marketplace, and install the plugin:

   ```sh
   claude plugin marketplace add mufid-experiments/fidstack
   claude plugin install fidstack@fidstack
   ```

   To install from inside a Claude Code session, run `/plugin install fidstack --marketplace mufid-experiments/fidstack` instead.
2. Restart Claude Code.
3. If you installed these skills with `npx skills` before, remove those copies, so that Claude Code loads each skill once:

   ```sh
   npx skills remove -g --agent claude-code -y agentmemoryloop agentmemoryloop-push agentmemoryloop-start agentmemoryloop-stop commit-changes draw heroku-create plan-greenfield-web-app
   ```

Claude Code puts the plugin name in front of each skill name. Run a skill as `/fidstack:<skill>`, for example `/fidstack:commit-changes`.

## Update the plugin

The plugin has no version number, so Claude Code treats every commit on `main` as a new version.

1. Update the marketplace and the plugin:

   ```sh
   claude plugin marketplace update fidstack
   claude plugin update fidstack@fidstack
   ```
2. Restart Claude Code.

## Install the skills in other tools

To install the skills in Cursor, Codex, or another tool that reads `SKILL.md` files, run:

```sh
npx skills add mufid-experiments/fidstack --skill '*' -g
```

To update the skills, and to install skills added to this repository since, run:

```sh
npx skills update -g --discover
```

The `agentmemoryloop` skill does not work in these tools, because it starts the plugin's `agentmemoryloop` agent. Every other skill works.

## Run the AgentMemory loop

The AgentMemory loop works on the repository's AgentMemory actions in the background. An AgentMemory action is a task stored in an AgentMemory server. The loop takes the pending actions one at a time. Each action ends as a pull request merged into the default branch without your review, or as a blocked action with a question for you.

The loop needs all of these:

- Claude Code with the `fidstack` plugin and the pstack plugin
- a running AgentMemory server
- git, Ruby 4 or newer, and the GitHub CLI (`gh`) with push and merge rights on the repository
- `sqlite3`, when you run the loop inside Conductor

Control the loop with the `/fidstack:agentmemoryloop` skill:

- To queue a task as an action, run `/fidstack:agentmemoryloop push <task>`. Inside Conductor, `push` starts a Conductor workspace for the task instead.
- To start the loop, run `/fidstack:agentmemoryloop start`. To also take actions from other AgentMemory projects, add their names after `start`.
- To stop the loop after the current action, run `/fidstack:agentmemoryloop stop`.
- To stop the loop immediately, run `/fidstack:agentmemoryloop stop now`. The interrupted action goes back to the queue.
- To see whether the loop runs and which actions it finished, run `/fidstack:agentmemoryloop status`, or `/fidstack:agentmemoryloop` alone.

A repository has one loop at a time. If the loop already runs in this session or in another open Claude Code session, `start` does nothing. After that session closes, `start` starts a new loop, and returns any action that the closed session left unfinished to the queue.

Inside Conductor, the loop pauses while a message waits for its session. After the session answers the message, the plugin's Stop hook (`hooks/hooks.json`) starts the loop again. For the details, see [How the loop works](skills/agentmemoryloop/SKILL.md#how-the-loop-works).

## Run the tests

The tests need Ruby 4 or newer. From the repository, run:

```sh
claude plugin validate .
ruby test/verify_test.rb
ruby test/deploy_source_test.rb
ruby test/agentmemory_loop_test.rb
```

The tests use local fakes of the `heroku` command, the Heroku API, the deployed app, and the AgentMemory server. They make no change to a real Heroku account or AgentMemory server.

To try a change in Claude Code before you merge it, run `claude --plugin-dir .` from the repository.
