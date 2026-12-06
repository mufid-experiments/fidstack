# Stack notes

Use this file in two places. In preflight, detect the stack. In step 4, prepare the code. Change only what the app is missing.

## Detect the stack

| File at the repository root | Stack | Buildpack |
| --- | --- | --- |
| `Gemfile` | Ruby. Rails if `config/application.rb` exists. | `heroku/ruby` |
| `package.json` | Node | `heroku/nodejs` |
| `uv.lock`, `poetry.lock`, `requirements.txt`, or `pyproject.toml` | Python | `heroku/python` |
| `go.mod` | Go | `heroku/go` |
| `Dockerfile` and none of the files above | Container | none, see [Container](#container) |

Heroku detects the buildpack by itself. Run `buildpacks:add` only where a section below says to.

For any other language, follow that language's getting-started article on devcenter.heroku.com.

## Every stack

- The web process must listen on the port in the `PORT` environment variable, on all interfaces. An app that binds to `localhost` or a fixed port fails with `R10`.
- The filesystem is wiped on every restart. SQLite databases and uploaded files do not persist. Use Postgres, and use object storage for uploads, as [external-services.md](external-services.md) describes.
- If a `Procfile` exists, its `web:` line starts the app. Add a `release:` line for database migrations, so that they run before each new release goes live.
- After you change a dependency file, update its lockfile and commit both. Heroku installs from the lockfile and fails the build when the two disagree.

## Local checks

Run the check for the stack at the end of step 4.

| Stack | Local check |
| --- | --- |
| Rails | `RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails runner 'puts Rails.application.class'` |
| Node | `npm run build`, if `package.json` has a `build` script |
| Django | `python manage.py check --deploy` |
| Other Python | `python -c 'import MODULE'`, with the module from the `web:` command |
| Go | `go build ./...` |

## Ruby and Rails

- If `Gemfile.lock` has no `x86_64-linux` under `PLATFORMS`, run `bundle lock --add-platform ruby x86_64-linux` and commit the lockfile. Lockfiles made on a Mac often lack it, and then the build fails. The same command also updates the lockfile after a `Gemfile` change.
- Heroku reads the Ruby version only from `RUBY VERSION` in `Gemfile.lock`, and it ignores `.ruby-version`. Without that section, the build uses the Heroku default Ruby. Add `ruby file: ".ruby-version"` to the `Gemfile` and run `bundle lock`. Keep `BUNDLED WITH` in `Gemfile.lock`, because the build installs that Bundler version.
- If the app uses SQLite, move the `sqlite3` gem to the development and test groups, and add `pg`. Set the production adapter to `postgresql`. Heroku Postgres sets `DATABASE_URL`, and Rails reads it.
- Use this `Procfile`. `db:prepare` loads the schema into an empty database. Use `db:migrate` instead on Rails older than 7.1.

  ```
  web: bundle exec puma -C config/puma.rb
  release: bin/rails db:prepare
  ```

- Set `RAILS_MASTER_KEY` from the key file without printing it. Use `config/credentials/production.key` if it exists, otherwise `config/master.key`:

  ```sh
  heroku config:set RAILS_MASTER_KEY="$(cat config/master.key)" -a APP >/dev/null
  ```

- If neither `config/credentials.yml.enc` nor `config/credentials/production.yml.enc` exists, the key file is useless. Set `SECRET_KEY_BASE` instead:

  ```sh
  heroku config:set SECRET_KEY_BASE="$(ruby -rsecurerandom -e 'print SecureRandom.hex(64)')" -a APP >/dev/null
  ```

- Rails 8 apps list `cache`, `queue`, and `cable` databases in the production section of `config/database.yml`. One Postgres add-on sets only `DATABASE_URL`, so the app cannot reach the other three. `db:prepare` reads every entry, so an entry that no database backs fails the release.
  - Find which entries the app uses. The app uses `cache` when production sets `config.cache_store = :solid_cache_store`. It uses `queue` when production sets `config.active_job.queue_adapter = :solid_queue`. It uses `cable` when `config/cable.yml` sets `adapter: solid_cable` for production.
  - Remove the entries that the app does not use.
  - With a Postgres outside Heroku, such as Neon, create one database for each entry on the same server, at no extra cost. Set the four URLs as [external-services.md](external-services.md) shows.
  - With Heroku Postgres, for each entry that the app uses, ask the user which fix to use:
    - Attach one more database, for example `heroku addons:create heroku-postgresql:essential-0 --as CACHE_DATABASE -a APP`. That command sets `CACHE_DATABASE_URL`, which Rails reads for the `cache` database. Each database costs $5 a month. The Solid Cache, Solid Queue, and Solid Cable setup stays as it is.
    - Remove the entry, and switch that feature to another adapter in production: Redis or memory for the cache, Sidekiq or `:async` for jobs, and Redis for Action Cable.
- Solid Queue runs jobs only in a process that starts it. Set the config var `SOLID_QUEUE_IN_PUMA=true` to run jobs inside the web dyno at no extra cost. Alternatively, add a worker process as the next item describes.
- If `config.hosts` is set in production, add `.herokuapp.com` to it. A blocked host returns 403.
- If the app builds JavaScript with `jsbundling-rails` or `cssbundling-rails`, run `heroku buildpacks:add --index 1 heroku/nodejs -a APP` and then `heroku buildpacks:add heroku/ruby -a APP`.
- Rails 7.1 and newer have a `/up` health route in `config/routes.rb`. It returns 200 when the app boots, even if the database is down.
- Background jobs need their own process type, for example `worker: bundle exec sidekiq` or `worker: bin/jobs`. Scale it with `heroku ps:scale worker=1 -a APP`. Ask first, because each worker dyno costs as much as a web dyno.

## Node

- Set `engines.node` in `package.json` to the major version from `node -v`. Without it, Heroku uses its own default version.
- Commit the lockfile. It tells Heroku whether to use npm, pnpm, or Yarn. For pnpm, set the `packageManager` field with a version.
- Heroku installs all dependencies and runs the `build` script. It runs `heroku-postbuild` instead of `build` if that script exists. Then it removes `devDependencies`. If the start command needs a package from `devDependencies`, move that package to `dependencies`.
- Without a `Procfile`, the web process is `npm start`. Make sure that the `start` script exists.
- A site with only static files needs a web server process, because Heroku has no static hosting.

## Python

- Write the local `major.minor` version to `.python-version`.
- Heroku picks the package manager from the lockfile: `uv.lock`, `poetry.lock`, or `requirements.txt`.
- Add `gunicorn` to the dependencies. The `Procfile` depends on the framework:
  - Django: `web: gunicorn PROJECT.wsgi`
  - Flask: `web: gunicorn MODULE:app`
  - FastAPI: `web: uvicorn MODULE:app --host 0.0.0.0 --port $PORT`
- For Django:
  - Add `.herokuapp.com` to `ALLOWED_HOSTS`, or every request returns 400.
  - Read `SECRET_KEY` and `DEBUG` from config vars.
  - Read the database from `DATABASE_URL`, for example with `dj-database-url`.
  - Set `STATIC_ROOT` and serve static files with WhiteNoise. The build runs `collectstatic`, and a `collectstatic` error fails the build.
  - Add `release: python manage.py migrate` to the `Procfile`.

## Go

- `go.mod` is required. Heroku reads the Go version from it.
- Read the port with `os.Getenv("PORT")`.
- An app with one `main` package gets a `web` process without a `Procfile`. An app with several needs a `Procfile` such as `web: bin/SERVER`.

## Container

Use a container only when the app needs its own `Dockerfile`. Add a `heroku.yml`:

```yaml
build:
  docker:
    web: Dockerfile
```

Run `heroku stack:set container -a APP` before the first push. Heroku then ignores the `Procfile`.

## Fir apps

New apps from `heroku apps:create` run on Cedar. An existing app runs on Fir when `heroku apps:info -a APP --json` shows `cnb` at `app.stack.name`. Fir apps differ in these ways:

- Fir reads buildpacks from `project.toml`. `heroku buildpacks:add` does not apply.
- The app must listen on `::` (IPv6) as well as IPv4.
- Fir has no Eco dynos. Its dyno sizes have names like `dyno-1c-0.5gb`.
- Fir has no `heroku.yml` and no container stack.
- `heroku logs` always streams on Fir, so `verify.rb` stops reading after at most 20 seconds.
