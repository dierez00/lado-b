# LADO B

A mobile cinema discovery and simulated booking app. This slice includes a
Flutter film archive with accounts, an event program, venue-local showtimes,
simulated seat booking, and administrator forms, all backed by the AdonisJS
6/MySQL API. ON AIR presents three scripted stations with local introductions;
YOUR FREQUENCY ranks movies by each member's tastes and explains why.

## Prerequisites

| Tool | Version | Needed for |
| --- | --- | --- |
| Node.js | 22.22.3 (`nvm use` reads `.nvmrc`) | API |
| Docker engine, or a local MySQL server | MySQL **8.4** (CI and reports use 8.4.13) | Database |
| Flutter | 3.50.1 (`frontend/.fvmrc`) | Mobile app and smoke checks |
| Android device or emulator; or Xcode and an iOS simulator | Current stable | Running the app. The host-network checks below work without them. |

## Quick start

Needs Docker, Node 22 (`nvm use`), curl and, for the phone, `adb` and Flutter.

```sh
scripts/dev-up.sh          # MySQL 8.4 in Docker, migrations, seeds, catalog, demo accounts, API on 127.0.0.1:3333
scripts/android-run.sh     # USB phone: adb reverse tcp:3333, then flutter run
scripts/dev-down.sh        # stop the API and MySQL (add --reset to delete the local database)
```

`dev-up.sh` is idempotent. It creates `backend/.env` with generated secrets only
when the file is missing or empty, keeps the data in the `lado-b-dev-mysql-data`
volume, and writes the API log to `.dev/api.log` (`--foreground` keeps the API in
the terminal). It uses `docker compose` (`docker-compose.yml`, MySQL bound to
127.0.0.1 only) and falls back to an equivalent `docker run` when the compose
plugin is not installed. `android-run.sh --device SERIAL` picks one of several
phones. With little storage on the phone, `android-run.sh --apk` builds an
arm64-only debug APK (`flutter build apk --debug --target-platform android-arm64
--split-per-abi`) and installs it with `adb install -r` instead of `flutter run`.

The catalog comes from TMDB when `TMDB_TOKEN` is set in `backend/.env` (a Read
Access Token; optional `TMDB_REGION`, default `MX`, and `TMDB_LANGUAGE`, default
`en-US`). Without a token, `dev-up.sh` loads clearly labelled SAMPLE data
(hand-written, TMDB-shaped fixtures; placeholder trailers, no posters) with
`node ace catalog:sync --fixtures`, then `node ace showtimes:generate` schedules
simulated showtimes. Run `node ace catalog:sync [--pages N]` and
`node ace showtimes:generate [--days N]` yourself to refresh. This product uses
the TMDB API but is not endorsed or certified by TMDB.

Two fictional demo accounts are created for local use only, by
`node ace dev:demo-accounts` (it refuses to run in production). The password
comes from `DEMO_PASSWORD` in `backend/.env` (default in `backend/.env.example`):

| Role | Email | Password |
| --- | --- | --- |
| Member | `demo.member@example.invalid` | `lado-b-demo-2030` |
| Administrator | `demo.admin@example.invalid` | `lado-b-demo-2030` |

The manual steps below do the same work by hand.

## Run the app locally

From the repo root, run once on a fresh checkout to generate local credentials
and start MySQL. Choose a different loopback port if 3307 is already in use, and
set `DB_PORT` to the same value in `backend/.env`.

```sh
(
  set -eu
  umask 077
  test ! -e backend/.env
  db_password=$(openssl rand -hex 24)
  sed -e "s/^DB_PASSWORD=$/DB_PASSWORD=$db_password/" \
      -e "s/^APP_KEY=$/APP_KEY=$(openssl rand -hex 32)/" \
      backend/.env.example > backend/.env
  export MYSQL_PASSWORD="$db_password"
  docker run --name lado-b-mysql -d -p 127.0.0.1:3307:3306 \
    -e MYSQL_RANDOM_ROOT_PASSWORD=1 -e MYSQL_DATABASE=lado_b \
    -e MYSQL_USER=lado_b -e MYSQL_PASSWORD mysql:8.4.13
)
```

Wait until `docker exec lado-b-mysql mysqladmin ping -h 127.0.0.1 --silent`
succeeds, then run:

```sh
cd backend
npm ci
node ace migration:run
node ace db:seed
node ace catalog:sync --fixtures   # or set TMDB_TOKEN and omit --fixtures
node ace showtimes:generate
npm run dev
```

In a second terminal, run from the repo root:

```sh
curl --fail http://127.0.0.1:3333/health
cd frontend
flutter pub get
dart run tool/check_backend.dart http://127.0.0.1:3333
dart run tool/check_accounts_catalog.dart http://127.0.0.1:3333
dart run tool/check_engagement.dart http://127.0.0.1:3333
dart run tool/check_cinema.dart http://127.0.0.1:3333
dart run tool/check_discovery.dart http://127.0.0.1:3333
flutter run
```

The event, cinema and radio seeds need no network credentials; films need `catalog:sync` (a TMDB token, or `--fixtures` sample data).
The smoke checks use disposable accounts and revoke their sessions; the cinema
check leaves one simulated booking. Run them only against a local test database.
For the admin forms, register an account, then use
`node ace admin:promote YOUR_REGISTERED_EMAIL` from the trusted backend console.
Sign in again to see **Profile → Cinema management**.

The debug app uses `10.0.2.2:3333` in the Android emulator and
`127.0.0.1:3333` in the iOS simulator. For a physical Android device on USB,
run `adb reverse tcp:3333 tcp:3333`, then
`flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3333`.
Profile and release builds require an explicitly configured HTTPS
`API_BASE_URL` origin. Never put credentials in a Dart define.

## Production

The API deploys to Railway from `backend/` (Dockerfile, MySQL service) and the
phone app ships as a signed release APK; see
[documentation/deployment-railway.md](documentation/deployment-railway.md).
Keep production secrets in `.env.railway.local` at the repo root (git-ignored,
not loaded by AdonisJS), never in `backend/.env.local`, which AdonisJS loads
automatically in development.

## Verify and resume

| Where | Command | Notes |
| --- | --- | --- |
| `backend/` | `npm run typecheck` | No database needed |
| `backend/` | `TZ=America/Monterrey npm test` | Needs the migrated MySQL; no seed required, and a loaded catalog is left as it was. If the dev API is running, use another port, e.g. `PORT=3340` |
| `backend/` | `npm run build` | Production output in `backend/build/` |
| `frontend/` | `dart format --set-exit-if-changed lib test tool` | Same scope as CI |
| `frontend/` | `flutter analyze` and `flutter test` | No API needed |

Stop the dev API with `Ctrl+C` and the database with `docker stop lado-b-mysql`.
To resume an existing dev database use `docker start lado-b-mysql`; do not
regenerate its password or app key. To start over, `docker rm -f lado-b-mysql`
and delete `backend/.env`, then repeat the first command above.

The last clean-install results are in the [test report](documentation/test-report.md).

## Documentation

| Read | For |
| --- | --- |
| [User manual](documentation/user-manual.md) | Member and administrator flows |
| [API examples](documentation/api-examples.md) | Postman collections and sample requests |
| [ERD](documentation/erd.md) | Every table and constraint |
| [Requirement traceability](documentation/traceability.md) | Brief requirements to code, tests and evidence |
| [Test report](documentation/test-report.md) | Observed install and test results |
| [Release checklist](documentation/release-checklist.md) | Device regression and demo rehearsal (pending runs) |
| Contracts: [accounts and catalog](documentation/accounts-catalog.md), [engagement and events](documentation/engagement-events.md), [cinema and booking](documentation/cinema-booking.md), [radio and recommendations](documentation/radio-discovery.md), [foundation](documentation/foundation.md) | Endpoint behavior |
| [Brand guide](documentation/identity.md) and [work tracker](odd/tasks/lado-b.md) | Identity and project status |
