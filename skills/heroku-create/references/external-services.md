# External services

Read this file when the user wants a database or file storage outside Heroku. Each provider section names the commands and the settings that worked on a real deploy in December 2026.

## Every provider

- Put the service in the cloud region next to the Heroku app. Heroku `us` runs in AWS `us-east-1` (Virginia). Heroku `eu` runs in AWS `eu-west-1` (Dublin).
- Never print a connection string or a key. Write the provider's output to a file that only you can read (`umask 077`), or pipe it straight into `heroku config:set ... >/dev/null`. Print only hosts and names.
- If creating a resource needs an admin credential, ask the user to create that resource in the provider's console. Then create the app's own credential, limited to that resource.
- A database that bills by compute time stays awake while anything polls it. Solid Queue polls every second and Solid Cable every 0.1 seconds. Tell the user how the dyno type changes the cost. An Eco dyno sleeps after 30 minutes without traffic, so the database can sleep too.

## Neon (Postgres)

1. Run `neon orgs list`. Then create the project in the region next to the app. The region list in `neon projects create --help` is out of date. For Heroku `eu`, the closest Neon region is `aws-eu-west-2` (London).

   ```sh
   neon projects create --name APP --region-id aws-us-east-1 --org-id ORG_ID --output json
   ```

2. Create one database for each entry in `config/database.yml`. All databases in a project share one compute, so extra databases cost nothing more.

   ```sh
   neon databases create --project-id PROJECT --branch main --name NAME --owner-name neondb_owner
   ```

3. Use the direct connection string, not the pooled one. Neon's pooler runs PgBouncer in transaction mode, which has no session advisory locks, and Rails migrations take one. `neon connection-string` prints the direct string unless you pass `--pooled`.

   ```sh
   heroku config:set -a APP \
     DATABASE_URL="$(neon connection-string main --project-id PROJECT --database-name NAME --role-name neondb_owner)" \
     >/dev/null
   ```

   Set `CACHE_DATABASE_URL`, `QUEUE_DATABASE_URL`, and `CABLE_DATABASE_URL` the same way for a Rails 8 app.
4. The Free plan gives each project 100 CU-hours a month, and a compute suspends after 5 minutes without queries. An always-on compute at the smallest size, 0.25 CU, uses about 182 CU-hours a month, so polling on a dyno that never sleeps runs out of Free hours mid-month. Neon then suspends the compute until the next month. On the Launch plan, the same compute costs about $19 a month.
5. After the first deploy, remove the Heroku Postgres add-on that Heroku adds by itself. Step 6 of the skill covers this.

## DigitalOcean Spaces (object storage)

1. `doctl` manages Spaces keys but not buckets. A key limited to one bucket can be created only after that bucket exists. Before that, the API answers `403 invalid grant`. Creating a bucket needs a full-access key, so ask the user to create the bucket in the control panel. Give them these values:
   - The team.
   - A region next to the app, such as `nyc3` for Heroku `us`.
   - A bucket name.
   - Restricted file listing, so that the bucket is private.
2. Create the app's key, limited to that bucket, and keep its output in a private file:

   ```sh
   doctl spaces keys create APP-heroku --grants "bucket=BUCKET;permission=readwrite" --output json
   ```

3. Set `SPACES_BUCKET`, `SPACES_ACCESS_KEY_ID`, and `SPACES_SECRET_ACCESS_KEY` from that file with `heroku config:set ... >/dev/null`.
4. For Rails, add `gem "aws-sdk-s3", require: false`, set `config.active_storage.service = :digitalocean` in production, and add this service to `config/storage.yml`:

   ```yaml
   digitalocean:
     service: S3
     endpoint: https://nyc3.digitaloceanspaces.com
     # Spaces ignores the region, but the S3 client requires one.
     region: us-east-1
     bucket: <%= ENV["SPACES_BUCKET"] %>
     access_key_id: <%= ENV["SPACES_ACCESS_KEY_ID"] %>
     secret_access_key: <%= ENV["SPACES_SECRET_ACCESS_KEY"] %>
   ```

   Spaces accepts the default checksums of `aws-sdk-s3` 1.247, so the service needs no checksum settings. The app fails to boot without `SPACES_BUCKET`, so set it before the first deploy.
5. Uploads that go from the browser straight to the bucket need a CORS rule on the bucket. Uploads that go through the app do not.
6. To prove that storage works, upload and delete one file from a one-off dyno:

   ```sh
   heroku run --no-tty --exit-code -a APP -- bin/rails runner \
     'b = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("probe"), filename: "probe.txt"); p b.download == "probe"; b.purge'
   ```
