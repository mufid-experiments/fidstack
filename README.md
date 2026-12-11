# fidstack

Agent skills for Claude Code, Cursor, Codex, and other agents that read `SKILL.md` files.

## Install

```sh
npx skills add mufid-experiments/fidstack --skill '*' --agent claude-code -g
```

## Update

```sh
npx skills update -g --discover
```

## Test

```sh
ruby test/verify_test.rb
ruby test/deploy_source_test.rb
ruby test/agentmemory_loop_test.rb
```

The tests run each script against fakes: a `heroku` command and local HTTP servers for Heroku and AgentMemory. They do not touch a real Heroku account or AgentMemory server.
