---
name: heroku-create
description: Create a Heroku app for the current project, push the code, fix whatever stops it from booting, and confirm it is live with a scripted check of the release, the commit, the dynos, the URL, and the logs. Use for /heroku-create and whenever the user wants to deploy, host, launch, or put a project live on Heroku, even if they do not name the command. Also use it to redeploy or repair a Heroku app, because every step reruns safely.
compatibility: Needs git, the Heroku CLI, and Ruby 2.6 or newer for scripts/verify.rb and scripts/deploy_source.rb.
---

# Heroku create

Take the project in the current git repository to a live Heroku app, and confirm it works before you say so.

Each step reads the current state first and changes only what is missing. A second run picks up where an earlier run stopped, so use this skill for redeploys too.

## 1. Preflight

Run these read-only checks and keep the answers. Later steps use them.

1. Run `heroku auth:whoami`. If it fails or prints no email, ask the user to run `heroku login` in their own terminal, because the browser login may not work through Claude Code's `!`. The login can also expire during a long run. When a later command fails with `OAuth token expired`, stop and ask again.
2. Run `git rev-parse --show-toplevel`. If the project is not a git repository, ask whether to run `git init` and commit the project.
3. Run `git status --porcelain`. Heroku builds only committed files. If there are uncommitted changes, list them and ask whether to commit them.
4. Run `git rev-parse --show-object-format`. If it prints `sha256`, Heroku's git server rejects the push. Plan to deploy through the Heroku Build API in steps 4 and 6.
5. Run `git remote get-url heroku`. If the remote exists, run `heroku apps:info --json` to read the app. An existing app means this run is a redeploy. Skip the app questions in step 2.
6. Detect the stack with the table in [references/stacks.md](references/stacks.md). If no file in the table exists, stop and ask the user which project to deploy. Note these facts:
   - The language and framework.
   - The web command.
   - The databases and other services the code uses.
   - Whether the app runs background jobs.
   - Whether the app stores uploaded files on local disk.
   - The config vars the code reads.
   - A health check path, if the app has one.
7. Read the README and any deploy docs. Note the credentials the app needs and the one-off tasks to run after a deploy. An SDK often reads its key from the environment by itself, so a search of the code for `ENV` misses it.
8. Run `heroku teams --json`. Ask about the owner in step 2 only if the list is not empty.

## 2. Ask the user

Ask only what the repository cannot answer, and skip questions that do not apply. In Claude Code, use `AskUserQuestion`. It takes up to 4 questions per call. Put the recommended option first, and put the detected value in its label. In other agents, ask all the questions in one message.

1. **App name.** Recommend the repository folder name in lowercase. A name has letters, digits, and dashes, starts with a letter, and has at most 30 characters. Names are global across Heroku. Offer "Let Heroku pick a name" as an option.
2. **Owner.** Personal account or one of the teams. Ask only when the user has teams.
3. **Region.** `us` or `eu`. Recommend `us`, which is the Heroku default, unless the user says that they or their users are in Europe.
4. **Dyno type.** The options are below. Put the price in each label. Recommend Basic, because an Eco dyno makes the first visitor after a quiet period wait while it wakes.
   - Eco: $5 a month for the account, and the dyno sleeps after 30 minutes without traffic.
   - Basic: $7 a month, and the dyno never sleeps.
   - Standard-1X: $25 a month.
5. **Database and other services.** For each service that preflight found, offer a Heroku add-on or a provider that the user names, such as Neon. The entry add-on plans are `heroku-postgresql:essential-0` at $5 a month and `heroku-redis:mini` at $3 a month. For a provider outside Heroku, read [references/external-services.md](references/external-services.md) before you ask.
6. **Background jobs.** Ask when the app runs background jobs. Offer to run them inside the web dyno at no extra cost, or in a worker dyno at the price of another dyno. Without a job runner, queued jobs never run.
7. **Uploaded files.** Ask when the app stores uploads on local disk, such as Rails Active Storage with `:local`. Heroku wipes the disk on every restart. Offer to keep local disk and lose the files, or to use object storage. For object storage, read [references/external-services.md](references/external-services.md).
8. **Config vars.** List the names the app needs. Never let a secret value reach the chat, because the transcript keeps it. A `!` command line is part of the transcript too. Read a secret from a local file instead, such as `config/master.key`. Otherwise, have the user copy the secret and type `! heroku config:set NAME="$(pbpaste)" -a APP >/dev/null`, or run the command in their own terminal. Heroku gives dynos no identity token, so an SDK that supports keyless workload identity needs a static key on Heroku.
9. **Health check.** If preflight found a health route, such as Rails `/up`, use it and do not ask. Otherwise, ask for a path and, optionally, a text that the page must contain. Recommend `/`.
10. **Stack questions.** Ask the questions that [references/stacks.md](references/stacks.md) raises for this stack, such as the Rails 8 databases.

The prices come from heroku.com/pricing in December 2026. If you can fetch that page, quote the current prices instead.

## 3. Confirm the plan

The next steps create paid resources and deploy code. Before you run them, show one summary:

- The app name, owner, and region.
- The dyno type, the add-ons with their plans, any resources at other providers, and the total cost per month.
- The files you will add or change, and the commit message.
- The branch you will push.

Continue only after the user says yes. Do not stop to ask again later, except for a force-push or for deleting a resource.

## 4. Prepare the code

Make the changes that [references/stacks.md](references/stacks.md) lists for the stack, and no others. Show the diff. Then commit it with a message in the repository's existing style. On the default branch, create a branch first.

In a SHA-256 repository that has a `Rakefile`, also add the deploy task, so that the team can redeploy without this skill. Copy `scripts/deploy_source.rb` to `script/heroku_deploy.rb`, and copy `assets/heroku.rake` to `lib/tasks/heroku.rake`. Commit both files unchanged.

Run the local check for the stack from [references/stacks.md](references/stacks.md). It finds missing files and boot errors before anything costs money. Pass dummy values for config vars that the app reads at boot, such as a bucket name. If the check fails because of the code, fix the code first. If it fails only because a tool is missing on this machine, tell the user and continue, because the Heroku build checks the same thing.

## 5. Create and provision

For each row, run the check. Run the create command only if the check shows that the resource is missing.

| Resource | Check | Create |
| --- | --- | --- |
| App | `heroku apps:info -a APP --json` | `heroku apps:create APP --region REGION` (add `--team TEAM` for a team). To let Heroku pick the name, leave out `APP` and read the name from the output. |
| Git remote | `git remote get-url heroku` | `heroku git:remote -a APP` |
| Add-on | its variable, such as `DATABASE_URL` or `CACHE_DATABASE_URL`, is in the config keys | `heroku addons:create PLAN -a APP` (add `--as NAME` for a second database), then `heroku addons:wait -a APP` |
| Service at another provider | the provider's list command | [references/external-services.md](references/external-services.md) |
| Buildpack | `heroku buildpacks -a APP` | `heroku buildpacks:add --index 1 BUILDPACK -a APP` (only where [references/stacks.md](references/stacks.md) says) |
| Config var | the key names in `heroku config -a APP --json` | `heroku config:set NAME=value -a APP >/dev/null` |

Follow these rules for config vars:

- Set every config var that the app reads at boot before step 6. The build boots the app to compile assets, and a missing variable fails the build.
- `heroku config:set` prints the values that it sets. Always send its output to `/dev/null`.
- `heroku config --json` prints every secret. Read only the keys: `heroku config -a APP --json | ruby -rjson -e 'puts JSON.parse($stdin.read).keys'`.
- Add-ons set their own variables, such as `DATABASE_URL` and `REDIS_URL`. Do not set those yourself.

If `apps:create` fails with "Name is already taken", ask for another name.

## 6. Deploy

1. If the repository uses SHA-256, run `bin/rails heroku:deploy`, or `bundle exec rake heroku:deploy` outside Rails. Without the task, run `ruby <this skill's folder>/scripts/deploy_source.rb` from the repository root. Then skip to item 4. The script uploads `git archive HEAD` through the Heroku Build API and names the build after the full commit hash. It reads the app from the `heroku` git remote, unless you pass `--app APP` or `bin/rails "heroku:deploy[APP]"`. It streams the build output, warns about uncommitted changes, and exits 0 only when the build succeeds.
2. Compare `git rev-parse HEAD` with `git ls-remote heroku refs/heads/main`. If they are equal, the code is already pushed. Go to step 7. Otherwise, run `git push heroku HEAD:main`. Heroku deploys only `main` or `master`, so this command also deploys a feature branch. Read the build output as it streams.
3. If the push is rejected as non-fast-forward, the app already has other code. Ask the user before you run `git push --force heroku HEAD:main`, because it replaces that code.
4. Run `heroku ps -a APP --json`. If no web dyno exists, run `heroku ps:scale web=1 -a APP`.
5. Set the dyno type that the user chose, for example `heroku ps:type web=basic -a APP`.
6. If the stack needs migrations and the Procfile has no `release:` line, run them once, for example `heroku run --no-tty --exit-code -a APP -- bin/rails db:migrate`.
7. Run the one-off tasks from the README the same way.
8. If the database is not a Heroku add-on, run `heroku addons -a APP --json`. On the first deploy of a Ruby app that uses `pg`, Heroku adds `heroku-postgresql:essential-0` by itself, even when `DATABASE_URL` is already set. It attaches as `HEROKU_POSTGRESQL_<COLOR>_URL`, and it costs $5 a month. Show it to the user, and ask before you destroy it.

## 7. Verify

Run the check script from the repository root, so that it compares against your `HEAD`:

```sh
ruby <this skill's folder>/scripts/verify.rb --app APP --path /up
```

Add `--expect TEXT` when the page has a text that only a working app shows. Rails `/up` shows no text, so leave `--expect` out for it. The script waits up to 180 seconds for a booting app, then prints one line per check:

| Check | Passes when |
| --- | --- |
| `release` | The newest release succeeded. A failed release phase fails here. |
| `commit` | The newest successful deploy is your `HEAD`. |
| `dynos` | Every web dyno is `up`, or `idle` for a sleeping Eco dyno. |
| `http` | The path returns 2xx after redirects, and the body contains the `--expect` text. |
| `logs` | No router errors or crashes appear since the release. Problems here are a warning, not a failure. |

Exit status 0 means live, 1 means a check failed, and 2 means a check could not run. Say the app is live only after exit 0.

A health route such as Rails `/up` can pass without a working database. If a page reads the database without side effects, run the script again on that page. Otherwise, query each database from a one-off dyno, for example `heroku run --no-tty --exit-code -a APP -- bin/rails runner 'p Post.count'`.

Then run the app's main flow once, such as its main form, and confirm the result. Ask first if the flow spends money, for example by calling a paid API.

## 8. Fix and redeploy

When the build or a check fails, find the cause in the evidence and fix it in the code. Then commit, push, and verify again. Do not hide a failure with a config change that only silences the error.

| Symptom | Where to look |
| --- | --- |
| The push fails with `the receiving end does not support this repository's hash algorithm` | The repository uses SHA-256. Deploy with `bin/rails heroku:deploy` or `scripts/deploy_source.rb`, as step 6 describes. |
| The push or the build fails | The build output. [references/stacks.md](references/stacks.md) lists the common causes for each stack. |
| A command fails with `OAuth token expired` | Ask the user to run `heroku login` in their own terminal. |
| `release` fails | `heroku releases:output VERSION -a APP` |
| `dynos` crashed, or `http` returns 503 | `heroku logs -a APP -n 300`. Find the first stack trace after `Starting process with command`. |
| `H10` App crashed | The app exits at boot. Read the logs. |
| `H14` No web processes | `heroku ps:scale web=1 -a APP` |
| `R10` Boot timeout | The app did not bind to `$PORT` within 60 seconds. |
| `H12` Request timeout | The request took more than 30 seconds. |
| `http` returns 400, 403, or 404 | The framework blocks the host or has no route for the path. Check the stack notes. |

Stop after three failed rounds. Report what you tried, the failing check, and the log lines that show the cause.

## Report

When the app is live, tell the user:

- The app URL, from the `http` line, and `https://dashboard.heroku.com/apps/APP`.
- The resources you created, at Heroku and at other providers, and their monthly cost.
- The files you changed and the commit.
- The output of `verify.rb`, and the result of the main-flow check.
- The redeploy command: `git push heroku HEAD:main`, or `bin/rails heroku:deploy` for a SHA-256 repository.
