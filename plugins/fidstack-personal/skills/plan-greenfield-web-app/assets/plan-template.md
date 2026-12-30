<!-- plan-greenfield-web-app -->

## Goal

{{GOAL}}

The user described the app like this:

{{DESCRIPTION}}

## Users

{{USERS}}

## First version

{{FEATURES}}

These features wait for a later version:

{{LATER}}

## Models

{{MODELS}}

## Pages

{{PAGES}}

## Stack

| Part | Choice |
| --- | --- |
| Language | Ruby {{RUBY_VERSION}} |
| Framework | Rails {{RAILS_VERSION}}, with the `rails new` defaults: Propshaft, import maps, Hotwire, Solid Cache, Solid Queue, Solid Cable, and Minitest |
| UI | Tabler {{TABLER_VERSION}} and Tabler Icons {{TABLER_ICONS_VERSION}} from jsDelivr, in the `{{TABLER_LAYOUT}}` layout |
| Database | PostgreSQL {{POSTGRES_MAJOR}}. A local server in development and test, and Neon in `{{NEON_REGION}}` in production |
| Files | Active Storage. Local disk in development and test, and the DigitalOcean Spaces bucket `{{BUCKET}}` in `{{SPACES_REGION}}` in production |

These versions were the newest releases on endoflife.date and npm on {{DATE}}. Use these exact versions.

## Decisions and assumptions

{{DECISIONS}}

## Before the production milestone

A person must do these steps, because the CLIs cannot:

- [ ] Log in to the `neon` CLI on the machine that runs the production milestone.
- [ ] Create the Spaces bucket `{{BUCKET}}` in `{{SPACES_REGION}}` in the DigitalOcean control panel. Restrict file listing, so that the bucket is private.
- [ ] Log in to `doctl` for Spaces on the same machine.

## How to work

- Do the milestones in order. Ship each milestone as its own pull request that links this issue. Start each milestone from the merged default branch.
- Read the comments on this issue before each milestone. A comment from the user overrides this plan.
- Test every feature. Write model tests for validations and rules, and integration tests for each page. Write a system test for each feature in "First version".
- A milestone is done when its checks pass, `bin/ci` passes, and the CI workflow passes on its pull request.
- When a pull request merges, tick its milestone's tasks in this issue.

## Milestones

### Scaffold

- [ ] If `ruby -v` shows a version other than {{RUBY_VERSION}}, install Ruby {{RUBY_VERSION}}. Then run `gem install rails -v {{RAILS_VERSION}}`.
- [ ] Generate the app in the repository root. `--name` sets the app name, because the folder name can be different, as in a Conductor workspace. `--force` replaces the README and the `.gitignore` that GitHub created.

  ```sh
  rails _{{RAILS_VERSION}}_ new . --name {{APP_NAME}} --database=postgresql --force
  ```

- [ ] Use a PostgreSQL {{POSTGRES_MAJOR}} server on `localhost` for development and test, as the `postgres` service in `.github/workflows/ci.yml` does. If no server runs, start one in Docker:

  ```sh
  docker run -d --name {{APP_NAME}}-postgres --restart unless-stopped -p 5432:5432 -e POSTGRES_PASSWORD=postgres postgres:{{POSTGRES_MAJOR}}
  ```

  Make `bin/setup` and `bin/rails test` connect to the server. Add to the README how to start the server.
- [ ] Load Tabler in `app/views/layouts/application.html.erb`. Put these lines before `stylesheet_link_tag :app`, so that the app's own CSS overrides Tabler:

  ```erb
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@tabler/core@{{TABLER_VERSION}}/dist/css/tabler.min.css">
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@tabler/icons-webfont@{{TABLER_ICONS_VERSION}}/dist/tabler-icons.min.css">
  <script src="https://cdn.jsdelivr.net/npm/@tabler/core@{{TABLER_VERSION}}/dist/js/tabler.min.js" defer></script>
  ```

- [ ] Build the page shell from https://preview.tabler.io/layout-{{TABLER_LAYOUT}}.html. Copy its markup into the layout, put the navigation from "Pages" in it, and delete the demo content. Show flash messages as Tabler alerts.
- [ ] Add an `ApplicationFormBuilder`, and set it as the `default_form_builder`. It renders Tabler form markup: `form-label`, `form-control`, `form-select`, `form-check`, and `is-invalid` with `invalid-feedback` for errors. Then every form matches Tabler, generated scaffolds included.
- [ ] Add the root page from "Pages".

Checks:

- `bin/ci` passes.
- `bin/dev` serves the root page inside the Tabler shell, and `/up` returns 200.

{{FEATURE_MILESTONES}}

### Production services

Deploying is not part of this plan. This milestone creates the production services and proves that the app works with them. A deploy sets the same variables on the host.

- [ ] Create a Neon project in the user's organization. Then create one database for each entry under `production` in `config/database.yml`. All databases in a project share one compute, so the extra databases cost nothing more.

  ```sh
  neon orgs list
  neon projects create --name {{APP_NAME}} --region-id {{NEON_REGION}} --pg-version {{POSTGRES_MAJOR}} --org-id ORG_ID --no-secrets --output json
  for name in {{DB_NAME}} {{DB_NAME}}_cache {{DB_NAME}}_queue {{DB_NAME}}_cable; do
    neon databases create --project-id PROJECT_ID --branch main --name "$name" --owner-name neondb_owner
  done
  ```

  If Neon refuses PostgreSQL {{POSTGRES_MAJOR}} in this region, use the newest version that it accepts, and say so in the pull request.
- [ ] In production, the app reads `DATABASE_URL`, `CACHE_DATABASE_URL`, `QUEUE_DATABASE_URL`, and `CABLE_DATABASE_URL`. Rails merges each variable over the matching entry in `config/database.yml`. Use Neon's direct connection strings. Do not use the pooled ones, because Neon's pooler runs PgBouncer in transaction mode, and Rails migrations need a session advisory lock. `neon connection-string` prints the direct string unless you pass `--pooled`.
- [ ] Run the migrations against Neon from this machine. Never print a connection string or a key.

  ```sh
  neon_url() { neon connection-string main --project-id PROJECT_ID --role-name neondb_owner --database-name "$1"; }
  RAILS_ENV=production \
    DATABASE_URL="$(neon_url {{DB_NAME}})" \
    CACHE_DATABASE_URL="$(neon_url {{DB_NAME}}_cache)" \
    QUEUE_DATABASE_URL="$(neon_url {{DB_NAME}}_queue)" \
    CABLE_DATABASE_URL="$(neon_url {{DB_NAME}}_cable)" \
    bin/rails db:prepare
  ```

- [ ] Store uploads in Spaces. Add `gem "aws-sdk-s3", require: false`. Set `config.active_storage.service = :digitalocean` in `config/environments/production.rb`. Add this service to `config/storage.yml`:

  ```yaml
  digitalocean:
    service: S3
    endpoint: https://{{SPACES_REGION}}.digitaloceanspaces.com
    # Spaces ignores the region, but the S3 client requires one.
    region: us-east-1
    bucket: <%= ENV["SPACES_BUCKET"] %>
    access_key_id: <%= ENV["SPACES_ACCESS_KEY_ID"] %>
    secret_access_key: <%= ENV["SPACES_SECRET_ACCESS_KEY"] %>
  ```

  From now on, the app needs `SPACES_BUCKET` to boot in production.
- [ ] Prove the Spaces service with a temporary key that only reaches the bucket. The key stays in a file that only you can read, and the probe does not touch the database:

  ```sh
  (umask 077; doctl spaces keys create {{APP_NAME}}-probe --grants "bucket={{BUCKET}};permission=readwrite" --output json > tmp/spaces-probe.json)
  key() { ruby -rjson -e 'k = JSON.parse(File.read("tmp/spaces-probe.json")); k = k.first if k.is_a?(Array); puts k.fetch(ARGV[0])' "$1"; }
  RAILS_ENV=production \
    SPACES_BUCKET={{BUCKET}} \
    SPACES_ACCESS_KEY_ID="$(key access_key)" \
    SPACES_SECRET_ACCESS_KEY="$(key secret_key)" \
    bin/rails runner 's = ActiveStorage::Blob.service; s.upload("probe.txt", StringIO.new("probe")); p s.download("probe.txt") == "probe"; s.delete("probe.txt")'
  doctl spaces keys delete "$(key access_key)" --force && rm tmp/spaces-probe.json
  ```

Checks:

- `bin/rails db:prepare` against Neon exits 0.
- The Spaces probe prints `true`.
- `doctl spaces keys list` does not show the Spaces probe key `{{APP_NAME}}-probe`.
