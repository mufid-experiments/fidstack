# fidstack

Agent skills for Claude Code, Cursor, Codex, and other agents that read `SKILL.md` files.

## Install

```sh
npx skills add OWNER/fidstack --skill '*' --agent claude-code -g
```

Replace `OWNER` with the GitHub account that hosts this repository. `--skill '*'` installs every skill, and `-g` installs them for every project. Run `npx skills update -g --discover` later to get changed and new skills.

## Skills

| Skill | What it does |
| --- | --- |
| [`heroku-create`](skills/heroku-create/SKILL.md) | Asks a few questions, creates a Heroku app, pushes the current project, and checks that the release, the dynos, and the URL work. Needs git, the Heroku CLI, and Ruby 4 or newer. |
| [`agentmemoryloop-start`](skills/agentmemoryloop-start/SKILL.md) | Starts `agentmemory-watch`, a background subagent that claims the repository's pending AgentMemory actions one at a time. A fresh poteto-mode subagent does each action, merges it as a pull request, and ends. Needs pstack, AgentMemory, the GitHub CLI, and Ruby 4 or newer. |
| [`agentmemoryloop-push`](skills/agentmemoryloop-push/SKILL.md) | Queues a task as an AgentMemory action for the repository, for the loop to pick up. |
| [`agentmemoryloop-stop`](skills/agentmemoryloop-stop/SKILL.md) | Stops the loop after its current action, or at once, and reports what it finished. |

## Test

```sh
ruby test/verify_test.rb
ruby test/deploy_source_test.rb
ruby test/agentmemory_loop_test.rb
```

The tests run each script against fakes: a `heroku` command and local HTTP servers for Heroku and AgentMemory. They do not touch a real Heroku account or AgentMemory server.
