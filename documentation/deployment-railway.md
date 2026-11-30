# Production deployment on Railway

This guide is for the project owner. The API runs from a Docker image built from
`backend/`, with Railway's MySQL service as the database. The mobile app is a
signed release APK that talks to the public HTTPS domain.

## Production secrets stay out of the repository

- Keep production values (Railway variables, keystore passwords) in
  `/.env.railway.local` at the repository root, or in a password manager. The file
  is git-ignored (`.env.*`) and the AdonisJS env loader does **not** read it.
- Do not put them in `backend/.env.local`: AdonisJS loads that file automatically
  in every environment except `test`, with higher priority than `backend/.env`, so
  a local `node ace` command or `scripts/dev-up.sh` could reach production.
  `scripts/dev-up.sh` also pins the local settings in the process environment.
- The `MYSQL*` fallback described below only applies when `NODE_ENV=production`.

## 1. Create the Railway project and database

1. In Railway, create a project and add a **MySQL** database service (the course
   requires MySQL or MariaDB). Railway exposes `MYSQLHOST`, `MYSQLPORT`,
   `MYSQLUSER`, `MYSQLPASSWORD`, `MYSQLDATABASE` and `MYSQL_URL` on that service.
2. Add a service from the GitHub repository and set **Settings → Source → Root
   Directory** to `backend`. Railway then reads `backend/railway.json`: Dockerfile
   build, `/health` healthcheck, restart on failure.

## 2. Variables for the API service

| Variable | Value | Notes |
| --- | --- | --- |
| `APP_KEY` | a random string of at least 32 characters | `openssl rand -hex 32`. Required in production. Keep it stable. |
| `DB_HOST` | `${{MySQL.MYSQLHOST}}` | Variable reference. Use your MySQL service's name instead of `MySQL`. |
| `DB_PORT` | `${{MySQL.MYSQLPORT}}` | |
| `DB_USER` | `${{MySQL.MYSQLUSER}}` | |
| `DB_PASSWORD` | `${{MySQL.MYSQLPASSWORD}}` | |
| `DB_DATABASE` | `${{MySQL.MYSQLDATABASE}}` | |
| `TMDB_TOKEN` | optional | Only for the explicit TMDB import command. |

`DB_*` is the app's contract. If you set none of them, the API falls back to the
`MYSQL*` variables, but only in production and only if the service can see them
(for example through references). Setting the references above is clearer.

Already set by the image: `NODE_ENV=production`, `HOST=0.0.0.0`. Railway injects
`PORT`. Do not set `DEMO_PASSWORD`: demo accounts are never created in production
(`node ace dev:demo-accounts` refuses to run).

Rate limiting behind Railway's proxy: in production the API trusts one proxy hop
(`TRUST_PROXY_HOPS`, default `1`), so the login and register limits use the client
address from `X-Forwarded-For`, and a client cannot choose its own address by
sending that header. Leave the default unless Railway documents more hops.

## 3. Deploy, domain and first seed

1. Under **Settings → Networking**, choose **Generate Domain**. Note the
   `https://<name>.up.railway.app` origin.
2. Add `RUN_SEED=true`, then deploy. On start the container runs
   `node ace migration:run --force`, then `node ace db:seed` (catalog, events,
   radio stations, streams and screenings; idempotent, no accounts), then serves.
3. After the first successful deploy, **delete `RUN_SEED`**. Migrations still run
   on every deploy; seeds run again only if you set the variable again.
4. Verify: `curl https://<name>.up.railway.app/health` returns
   `{"data":{"status":"ready"}}`, and `/radio/stations` lists three stations.
5. Create the first administrator by registering in the app, then running
   `node ace admin:promote <registered email>` against production from the
   service's shell (`railway ssh`, or the dashboard) or `railway run`.

## 4. Release APK

Create the keystore once and keep it (and an offline backup) with the owner. If it
is lost, installed copies cannot be updated.

```sh
keytool -genkeypair -v -keystore ~/lado-b-release.jks -alias lado-b \
  -keyalg RSA -keysize 2048 -validity 10000
cp frontend/android/key.properties.example frontend/android/key.properties
# edit key.properties: storeFile (absolute path), storePassword, keyAlias, keyPassword
scripts/android-release.sh https://<name>.up.railway.app          # all ABIs
scripts/android-release.sh https://<name>.up.railway.app --arm64  # smaller, arm64 only
```

`key.properties` and `*.jks` are git-ignored. The release build **fails** when
`key.properties` is missing, so a release is never signed with the public debug
key by accident; `LADOB_ALLOW_DEBUG_SIGNING=1` overrides this for a local-only
smoke build that must not be distributed. The script refuses non-HTTPS origins
and origins with a path. Output: `frontend/build/app/outputs/flutter-apk/`.
Verify with `apksigner verify --print-certs <apk>` (Android build-tools).

## 5. Local image check (optional)

```sh
docker build -t lado-b-api backend
docker run --rm --network host -e PORT=3394 -e APP_KEY=<32+ chars> \
  -e DB_HOST=127.0.0.1 -e DB_PORT=3307 -e DB_USER=lado_b -e DB_PASSWORD=<local> \
  -e DB_DATABASE=lado_b lado-b-api
```

Use a disposable local database, never the production one.
