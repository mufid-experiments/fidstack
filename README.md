# fidstack

Agent skills for Claude Code, Cursor, Codex, and other agents that read `SKILL.md` files.

## Install

```sh
npx skills add OWNER/fidstack --skill heroku-create
```

Replace `OWNER` with the GitHub account that hosts this repository. Add `-g` to install the skill for every project instead of the current one.

## Skills

| Skill | What it does |
| --- | --- |
| [`heroku-create`](skills/heroku-create/SKILL.md) | Asks a few questions, creates a Heroku app, pushes the current project, and checks that the release, the dynos, and the URL work. Needs git, the Heroku CLI, and Ruby 2.6 or newer. |

## Test

```sh
ruby test/verify_test.rb
ruby test/deploy_source_test.rb
SCRIPT_RUBY=/usr/bin/ruby ruby test/deploy_source_test.rb   # the script on macOS system Ruby 2.6
```

The tests run `skills/heroku-create/scripts/verify.rb` and `deploy_source.rb` against a fake `heroku` command and a local HTTP server. They do not touch a real Heroku account.
