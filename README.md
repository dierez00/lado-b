# LADO B

A mobile cinema discovery and simulated booking app. The foundation currently
ships an original Flutter shell and a working AdonisJS 6/MySQL readiness check.
Movie data, accounts, bookings, radio playback, and recommendations are not yet
available. See the [delivery tracker](odd/tasks/lado-b.md).

## Run the foundation

Use Node **22.22.3** (`nvm use`), Flutter **3.50.1**, and a local Docker engine
or MySQL **8.4** server. Running the mobile shell needs an Android device or
emulator, or Xcode and an iOS simulator. A host-network check below also works
without a mobile SDK.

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
npm run dev
```

In a second terminal, run from the repo root:

```sh
curl --fail http://127.0.0.1:3333/health
cd frontend
flutter pub get
dart run tool/check_backend.dart http://127.0.0.1:3333
flutter run
```

The debug app uses `10.0.2.2:3333` in the Android emulator and
`127.0.0.1:3333` in the iOS simulator. For a physical Android device on USB,
run `adb reverse tcp:3333 tcp:3333`, then
`flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3333`.
Profile and release builds require an explicitly configured HTTPS
`API_BASE_URL` origin. Never put credentials in a Dart define.

## Verify and resume

- Backend: `npm run typecheck`, `npm test` while the migrated MySQL is running,
  and `npm run build`, from `backend/`. If the dev API is already running, use
  another port for the test server, e.g. `PORT=3340 npm test`.
- Frontend: `flutter analyze` and `flutter test`, from `frontend/`.
- Stop the dev API with `Ctrl+C` and stop the database with
  `docker stop lado-b-mysql`. To resume an existing dev database use
  `docker start lado-b-mysql`; do not regenerate its password or app key.

Read the [current API and model](documentation/foundation.md),
[brand guide](documentation/identity.md), and [next work units](odd/tasks/lado-b.md).
