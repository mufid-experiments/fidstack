# fidstack

A Claude Code plugin marketplace with one plugin, `fidstack`. The plugin holds agent skills, the `agentmemoryloop` agent that does the AgentMemory loop, and the `draw` agent that draws the pictures of the draw skill. Other agents that read `SKILL.md` files can use most of the skills too.

## Install

```sh
claude plugin marketplace add mufid-experiments/fidstack
claude plugin install fidstack@fidstack
```

Inside a Claude Code session, `/plugin install fidstack --marketplace mufid-experiments/fidstack` does both steps. Restart Claude Code after you install or update the plugin.

Claude Code namespaces the plugin's skills. Invoke them as `/fidstack:<skill>`, for example `/fidstack:commit-changes`.

If you installed these skills with `npx skills` before, remove those copies, so that Claude Code loads each skill once:

```sh
npx skills remove -g --agent claude-code -y agentmemoryloop agentmemoryloop-push agentmemoryloop-start agentmemoryloop-stop commit-changes draw heroku-create plan-greenfield-web-app
```

## Update

```sh
claude plugin marketplace update fidstack
claude plugin update fidstack@fidstack
```

The plugin has no version number, so Claude Code treats every commit on `main` as a new version.

## Other agents

Cursor, Codex, and other agents that read `SKILL.md` files install the skills with `npx skills`:

```sh
npx skills add mufid-experiments/fidstack --skill '*' -g
npx skills update -g --discover
```

The agentmemoryloop skill works only in Claude Code with the plugin, because it starts the plugin's `agentmemoryloop` agent.

## AgentMemory loop

`/fidstack:agentmemoryloop` takes a subcommand as its first argument:

- `push <task>` queues a task as an AgentMemory action of the repository.
- `start` starts the `agentmemoryloop` agent in the background, and the agent works off the repository's AgentMemory actions.
- `stop` stops the agent after the current action, and `stop now` stops it at once.
- `status`, or no subcommand, reports the loop.

A repository runs one agent at most. The start subcommand starts nothing while the agent runs in this session or in another open Claude Code session. It replaces the run of a session that has closed.

Conductor sends a queued message only after the session's turn ends, and the turn lasts as long as the agent runs. So in Conductor, the agent ends when a message waits for its session. After the session answers the message, the plugin's Stop hook (`hooks/hooks.json`) tells it to start the loop again. The loop keeps its run and its finished actions. It runs until you stop it, for example with `/fidstack:agentmemoryloop stop` or by saying "stop the agentmemoryloop".

## Test

```sh
claude plugin validate .
ruby test/verify_test.rb
ruby test/deploy_source_test.rb
ruby test/agentmemory_loop_test.rb
```

The tests run each script against fakes: a `heroku` command and local HTTP servers for Heroku and AgentMemory. They do not touch a real Heroku account or AgentMemory server.

To try a change in Claude Code before you merge it, start a session with `claude --plugin-dir .` from the repository.
