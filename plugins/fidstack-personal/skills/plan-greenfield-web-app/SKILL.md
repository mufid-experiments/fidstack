---
name: plan-greenfield-web-app
description: Turn the user's description of a new web app into a build plan, and file the plan as a GitHub issue in a blank git repository. The plan pins the newest Ruby and Rails, and uses Tabler UI, Neon Postgres, and DigitalOcean Spaces unless the user asks for other parts. Use for /plan-greenfield-web-app, and whenever the user wants to plan, spec, or start a new web app in an empty repository.
compatibility: Needs git, Ruby, and the GitHub CLI (gh) logged in with rights to create issues. Checks the neon and doctl logins, but does not use those CLIs.
---

# Plan a greenfield web app

Write a plan that an agent can build a new web app from, and file the plan as a GitHub issue. The agent that builds the app cannot see this conversation, so the issue must contain everything that the agent needs.

This skill only plans. It does not run `rails new`, commit, or create cloud resources, so the repository stays blank.

DESCRIPTION is the app that the user describes, in the command arguments or in the conversation. If there is none, ask for it.

## 1. Check the repository

1. Run `git rev-parse --show-toplevel`. If it fails, stop. Tell the user to run the skill in a blank git repository, which is empty or contains only files that GitHub adds to a new repository, such as `README.md`. For example, the user can create one with `gh repo create NAME --private --clone`.
2. Run `git ls-files --cached --others --exclude-standard`. The repository is blank when the list contains only files that GitHub adds to a new repository: `README*`, `LICENSE*`, `.gitignore`, and `.gitattributes`. If the list contains any other file, stop and name the files, because this skill plans new apps only.
3. Run `gh repo view --json name,url,hasIssuesEnabled`.
   - If the command fails because the repository has no GitHub remote, ask whether to create a private repository with `gh repo create NAME --private --source . --remote origin`. Recommend the folder name as NAME.
   - If `hasIssuesEnabled` is false, ask before you run `gh repo edit --enable-issues`.
4. Run `gh issue list --state open --json number,url,body --limit 100`. A body that contains `<!-- plan-greenfield-web-app -->` is a plan from an earlier run. If one exists, ask whether to replace that issue's body or to file a new issue.
5. Run `neon me` and `doctl account get`. The plan's last milestone needs both CLIs. If either command fails, note it for the report and go on.

APP_NAME is the repository `name` in lowercase, with dashes between words. Do not use the folder name, because a Conductor workspace folder has an unrelated name.

## 2. Fill the gaps in the description

Read DESCRIPTION. Ask only about gaps whose answer changes the models, the sign-in, or the features of the first version. In Claude Code, call `AskUserQuestion` once, with up to 4 questions, and put the recommended option first. In other agents, ask all the questions in one message. These gaps are common:

- Who uses the app, and how people get an account: they sign up, an admin invites them, or one person uses the app alone.
- The main records, and how they relate.
- The flow that the first version must support.
- Whether users upload files.

Decide every other gap yourself, and list each decision in the plan. The user can correct the decisions in the issue.

The plan uses this stack unless DESCRIPTION asks for something else, such as SQLite or Tailwind:

| Part | Default |
| --- | --- |
| Backend | The newest Ruby and the newest Rails |
| UI | Tabler, https://tabler.io/admin-template |
| Database | Neon Postgres in production, and a local PostgreSQL server in development and test |
| File storage | DigitalOcean Spaces in production |

For each part that DESCRIPTION changes, rewrite the parts of the template that use it, and list the change as a decision.

## 3. Look up the versions and pick the names

Never take a version from memory. Run this command:

```sh
ruby -rjson -ropen-uri -e '
  %w[ruby rails postgresql].each { |p| puts "#{p} #{JSON.parse(URI("https://endoflife.date/api/v1/products/#{p}/releases/latest").read).dig("result", "latest", "name")}" }
  %w[@tabler/core @tabler/icons-webfont].each { |p| puts "#{p} #{JSON.parse(URI("https://registry.npmjs.org/#{p}/latest").read)["version"]}" }'
```

It prints the newest releases of Ruby, Rails, and PostgreSQL from endoflife.date, and the newest Tabler packages from npm. If a line has no version, stop and show the output.

Pick the regions from the row where most users are. If DESCRIPTION does not say, use the first row, because Heroku's `us` region runs in the same AWS region.

| Users | NEON_REGION | SPACES_REGION |
| --- | --- | --- |
| North America | `aws-us-east-1` | `nyc3` |
| US west coast | `aws-us-west-2` | `sfo3` |
| Europe | `aws-eu-central-1` | `fra1` |
| Asia | `aws-ap-southeast-1` | `sgp1` |
| Australia | `aws-ap-southeast-2` | `syd1` |

## 4. Write the plan

1. Copy [assets/plan-template.md](assets/plan-template.md) to a file from `mktemp`. FILE is that file. Keep FILE outside the repository, so that the repository stays blank.
2. If no feature of the first version stores files, delete each line and each task of FILE that mentions Spaces, in any letter case. List this as a decision.
3. Replace each placeholder in FILE:

   | Placeholder | Value |
   | --- | --- |
   | `{{APP_NAME}}` | APP_NAME |
   | `{{DB_NAME}}` | APP_NAME with underscores in place of dashes |
   | `{{RUBY_VERSION}}`, `{{RAILS_VERSION}}` | The versions from step 3 |
   | `{{POSTGRES_MAJOR}}` | The major part of the PostgreSQL version from step 3, such as `19` |
   | `{{TABLER_VERSION}}`, `{{TABLER_ICONS_VERSION}}` | The `@tabler/core` and `@tabler/icons-webfont` versions from step 3 |
   | `{{NEON_REGION}}`, `{{SPACES_REGION}}` | The regions from step 3 |
   | `{{BUCKET}}` | APP_NAME, a dash, and the output of `ruby -rsecurerandom -e 'puts SecureRandom.hex(3)'`. All DigitalOcean customers share the bucket names, so the suffix avoids a name that is taken. |
   | `{{TABLER_LAYOUT}}` | `vertical`, a sidebar, for an app with many sections. `horizontal`, a top bar, for an app with a few sections. |
   | `{{DATE}}` | Today's date, as YYYY-MM-DD |
   | `{{DESCRIPTION}}` | DESCRIPTION word for word, with `> ` at the start of each line |

4. Write the sections that the template leaves to you. Name real things: tables, columns, routes, and pages. Do not write application code. Schemas, routes, and commands are enough.

   | Placeholder | Content |
   | --- | --- |
   | `{{GOAL}}` | 2 or 3 sentences. Say who uses the app, what it does for them, and what the first version must prove. |
   | `{{USERS}}` | Each role, what it can do, and how it gets an account. |
   | `{{FEATURES}}` | A numbered list of the features without which the app fails DESCRIPTION. Give each feature a check that a person can do in a browser, such as "Sign in as a nurse, add a patient, and see the patient at the top of Patients." |
   | `{{LATER}}` | A list of the features that DESCRIPTION suggests and the first version can do without. |
   | `{{MODELS}}` | One table per model, with the name, Rails type, null rule, default, and index of each column. Under each table, list the associations and the validations. |
   | `{{PAGES}}` | A table with each route, its page, the roles that can open it, and the Tabler parts that it uses, such as a card, a table, a form, or an empty state. Then list the navigation items in order. |
   | `{{FEATURE_MILESTONES}}` | One `### Title` section per milestone, in build order, in the form of the "Scaffold" milestone: tasks as checkboxes, then checks. Each milestone delivers features from end to end: migration, model, routes, pages, and tests. Keep each milestone small enough for one pull request. |
   | `{{DECISIONS}}` | One bullet for each default that you kept or changed and for each gap that you filled, with the reason. Include the regions and the Tabler layout. |

   If users sign in, start `{{FEATURE_MILESTONES}}` with a sign-in milestone. It runs `bin/rails generate authentication`, and it builds the sign-in page from https://preview.tabler.io/sign-in.html. The generator adds no sign-up, so add a sign-up page when people sign up themselves.
5. Check FILE:
   - `grep -n '{{' FILE` prints nothing.
   - `wc -c < FILE` prints less than 65536, which is the GitHub limit for an issue body.
   - Each feature in "First version" belongs to a milestone that tests it.

## 5. File the issue

Run `gh issue create --title "Build APP_NAME: PITCH" --body-file FILE`. PITCH is a few words that say what the app does. To replace the plan that step 1 found, run `gh issue edit NUMBER --body-file FILE` instead.

## 6. Report

Tell the user:

- The issue URL.
- The pinned versions and the regions.
- The decisions that the user is most likely to change.
- What a person must do before the production milestone: create the Spaces bucket, and log in to each CLI that the plan uses and that failed in step 1.
- The next steps. An agent builds the app from the issue, for example through `/fidstack-exp:agentmemoryloop push`. Then `/fidstack-personal:heroku-create` deploys the app.
