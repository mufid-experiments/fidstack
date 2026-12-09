# fidstack

Agent skills for Claude Code, Cursor, Codex, and other agents that read `SKILL.md` files.

## Install

```sh
npx skills add OWNER/fidstack --skill '*' --agent claude-code -g
```

Replace `OWNER` with the GitHub account that hosts this repository. `--skill '*'` installs every skill, and `-g` installs them for every project.

## Update

```sh
npx skills update -g --discover
```

This gets changed skills and new ones.

## Test

```sh
ruby test/verify_test.rb
ruby test/deploy_source_test.rb
ruby test/agentmemory_loop_test.rb
```

The tests run each script against fakes: a `heroku` command and local HTTP servers for Heroku and AgentMemory. They do not touch a real Heroku account or AgentMemory server.
