# Clean-install regression report

**Date:** 2026-11-30 · **Branch:** `feat/lado-b` at `e0aa852` · **Scope:** LB-06.1

Result: **all runnable checks passed**. Device, hosted CI and live TMDB checks
were NOT RUN (see the last section).

## Environment

| Item | Observed value |
| --- | --- |
| Host | Linux x86_64, local workstation |
| Node / npm | 22.22.3 / 10.9.8 |
| Database | `mysql:8.4.13` in a throwaway Docker container (`mysqld 8.4.13`) |
| Time zone | `TZ=America/Monterrey` |
| Flutter / Dart | 3.50.1 / 3.14.0 |
| Credentials | Fictional, single-use database password and a random `APP_KEY` passed as environment variables; no `.env` file created |

The container used loopback port 33307, was empty before the run and was removed
afterward. Variables: `NODE_ENV=test`, `HOST=127.0.0.1`, `PORT=3340`,
`DB_HOST=127.0.0.1`, `DB_PORT=33307`, `DB_USER=lado_b`, `DB_DATABASE=lado_b`.

## Backend (`backend/`)

| Step | Command | Observed result |
| --- | --- | --- |
| Install | `npm ci` | Succeeded from the lockfile |
| Type check | `npm run typecheck` | No errors |
| Migrate | `node ace migration:run` | 6 migrations applied in 2.21 s; 21 application tables plus 2 Adonis schema tables |
| Seed | `node ace db:seed` (run twice) | 4 seeders completed both times; counts after: 5 movies, 4 events, 3 stations, 2 cinemas, 21 showtimes, 4 soundtracks |
| API tests | `npm test` | **15 passed (15)**, 3 s |
| Build | `npm run build` | Succeeded; the build prints the production start instructions |

Test files: `accounts` (2), `catalog` (2), `cinema` (4), `discovery` (2),
`engagement` (4) and `health` (1), all under `backend/tests/functional/`.

## Frontend (`frontend/`)

| Step | Command | Observed result |
| --- | --- | --- |
| Dependencies | `flutter pub get` and `flutter pub get --enforce-lockfile` | Succeeded; lockfile unchanged |
| Format | `dart format --set-exit-if-changed lib test` | 32 files, 0 changed, exit 0 |
| Format (CI scope) | `dart format --output=none --set-exit-if-changed lib test tool` | 37 files, 0 changed, exit 0 |
| Analyze | `flutter analyze` | No issues found |
| Tests | `flutter test` | **21 passed, 0 failed** |

## Live smoke checks

A development API (`node ace serve`, `NODE_ENV=development`, port 3341) ran
against the seeded database. Each Dart tool in `frontend/tool/` reached it
through the mobile HTTP repositories and exited 0.

| Command | Confirmation message |
| --- | --- |
| `dart run tool/check_backend.dart` | API and database readiness |
| `dart run tool/check_accounts_catalog.dart` | Registration, profile and genres, detail, upcoming, logout |
| `dart run tool/check_engagement.dart` | Private favorites, public reviews and events, per-account inbox reads |
| `dart run tool/check_cinema.dart` | Venue-local showtimes, atomic booking, independent histories, admin protection |
| `dart run tool/check_discovery.dart` | Three station programs, transcript fallback, two distinct recommendation profiles |

`GET /health` returned `{"data":{"status":"ready"}}` before the checks.

## Observations (not defects in this unit)

- `npm audit --omit=dev` reports 13 advisories (11 moderate, 2 high), including
  `@adonisjs/core`, `@adonisjs/http-server` and `@faker-js/faker`. Versions are
  pinned by the project and were not changed here. Review before any
  public deployment.
  **Reviewed 2026-12-09:** both high advisories and the `minimatch` one are fixed
  with `overrides` in `backend/package.json`. Eight moderate ones remain. All come
  from `@adonisjs/http-server` 7, whose fixes exist only for AdonisJS 7, while the
  course requires AdonisJS 6. None is reachable in this API: they need a redirect
  or the `slug()` route matcher, and the code uses neither. Do not run
  `npm audit fix --force`; it installs incompatible major versions.
- `flutter pub get` notes 5 packages with newer versions outside the current
  constraints. No action taken.

## NOT RUN

| Check | Reason |
| --- | --- |
| Android or iOS device and emulator runs | No device, emulator or Xcode used in this unit; see the [release checklist](release-checklist.md) |
| Native audio playback and secure token storage | Need a physical device or emulator |
| Hosted GitHub Actions CI | No push or remote access in this environment; the workflow commands were run locally instead |
| Live TMDB import | No authorized token; import is covered with injected fixtures only |
| `npm run dev` hot-reload server flow | Replaced by `node ace serve` for the smoke checks |
| Release or profile mobile builds | Require an HTTPS `API_BASE_URL` and signing configuration |

## Cleanup

The API process and the `lado-b-lb06-mysql` container were stopped and
removed. No `.env`, build output or database file was added to Git.
