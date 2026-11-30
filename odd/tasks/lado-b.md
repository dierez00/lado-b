# LADO B implementation

## Objective

Deliver the UTD Unit III mobile cinema project: a Flutter client, an AdonisJS 6 API and MySQL, with all 20 core requirements, scripted ON AIR discovery, and the team's candidate PLUS, YOUR FREQUENCY. Course approval, team size and deadline remain to be confirmed. Build from the accepted plan in the chat; no payment, commercial ticketing, push service or live radio.

## Delivery rules

- Work locally on `feat/lado-b`; no remote delivery is requested. Forecast: well above 400 authored lines; ask once about the chained PR strategy before the first commit. The threshold does not change implementation or test scope.
- Effective TDD: no existing project or session TDD configuration was found at kickoff; ordinary verification applies. Backend commands: `npm run typecheck`, `npm test`, `npm run build`; frontend commands: `flutter analyze`, `flutter test`. Verify database flows against MySQL, not SQLite.
- Normalize, verify and document each behavior before checking it off. Only observed test results count. Local receipt-driven review is off per `gentle-ai review mode status`.
- User-facing UI and technical artifacts are English. Do not commit credentials, pretend academic approval, or imply mock assets are cleared.

## Work units

- [ ] **LB-01 — Foundations.** AdonisJS 6 and Flutter scaffolds, MySQL migration and readiness, local environment template, CI, English theme/app shell, first ERD and API examples. Acceptance: backend and database start locally; a Flutter integration harness demonstrates the response; verify the device run separately if no supported device is available.
- [ ] **LB-02 — Accounts and catalog.** Opaque session lifecycle, profile and preference editing, local movie IDs, TMDB import, catalog, genre/year/title search, countdown and detail. Acceptance: signed-in device flow with persisted profile and catalog data; negative auth and import fixture tests.
- [ ] **LB-03 — Engagement and events.** Favorites, reviews, simulated events and release/event inbox. Acceptance: reload preserves data, private data is scoped, publishing does not duplicate notifications.
- [ ] **LB-04 — Cinema and admin.** Cinema, rooms, date-based showtimes, seat selection, atomic simulated booking, and role-protected management screens. Acceptance: admin can manage all four resource types; regular users cannot; concurrent and mixed-seat tests prove database integrity.
- [ ] **LB-05 — Radio and recommendations.** Three scripted themed stations, original or cleared audio, soundtrack links, explainable ranking, station-filtered recommendations. Acceptance: working playback and fallback; two profiles give materially different results. Instructor confirmation gates claiming the PLUS for grading.
- [ ] **LB-06 — QA and delivery evidence.** Device regression, clean install, API examples, test reports, setup/manual, updated ERD, requirement traceability, and rehearsal. Acceptance: no blocking mandatory-flow defects; externally owned approvals and real-device/team evidence are recorded honestly.

## Progress and recovery

- LB-01 source is implemented locally and intentionally uncommitted. Confirm the chain strategy before the first commit. No remote changes were made. The starter repository had no previous code or project-specific registry.
- LB-01 observed: Node 22.22.3 `npm ci`, `npm run typecheck`, `npm test` (1/1), `npm run build`; MySQL 8.4.13 migration, 503 before migration and 200 afterward; Flutter 3.50.1 analysis and 7/7 tests; the Dart smoke tool reached the compiled API through the mobile HTTP repository. Independent readback reproduced the analyzer, 7 tests, typecheck and live readiness.
- LB-01 pending: Android/iOS device and hosted GitHub CI were not run; Android release signing requires non-debug configuration for distribution. The local disposable test services were stopped after verification.
- LB-01 rollback scope: root setup files, backend and frontend scaffolds, initial CI, and foundation documentation. No existing project code was replaced.
- The Git index preserves the LB-01 baseline; do not stage LB-02 with it. No commit has been made while the delivery topology is unresolved.
- LB-02 source is implemented and independently verified locally; it remains unstaged. The LB-01 staged tree was verified unchanged (`837fa4d930fa6b2a2a7a05327aed318a906f3108`). No Git remote or commit was created.
- LB-02 proof: `npm ci`, type check, migration and idempotent fictional seed, Japa 5/5 on MySQL 8.4.13, production build, Flutter lockfile/format/analyze and 11/11 tests. The Dart host harness used the actual mobile repositories against the compiled API to verify registration, sign-in, profile/genre persistence, search/detail/upcoming, and logout. Local disposable test services were stopped.
- LB-02 pending: native mobile and secure-storage evidence, hosted CI, and live TMDB import with an authorized token. Import was exercised with fixtures only. Now Showing is intentionally empty until LB-04 publishes local screenings.
- LB-02 rollback boundary: unstaged account/catalog UI and API code, local catalog and auth migrations, optional TMDB importer, related dependencies, and account/catalog docs; keep the staged LB-01 baseline intact.
- LB-02 boundary is saved separately in the local Git directory as `lado-b/lb02.patch` against LB-01; LB-02 alternate-index tree is `f27335a8f0007bbaadbe564ceb9e5c913235d6be`. The active staged tree remains LB-01.
- LB-03 source is implemented and independently verified locally, with changes unstaged. It includes private favorites, public reviews, a fictional event program, role-protected event publication, and a per-account in-app inbox for release and event announcements.
- LB-03 proof: clean install, migration, repeatable seed and production build were observed by the implementation actor. Independent backend typecheck and Japa 9/9 passed against disposable MySQL 8.4.13 in `America/Monterrey`; Flutter analyze and 14/14 tests passed. The parent and independent verifier reproduced the live Dart smoke check for favorites, reviews, events, and independent read state across two accounts. Local disposable test services were stopped.
- LB-03 pending: native devices, hosted CI, and live TMDB were not exercised. Full cinema and administrative workflows remain LB-04.
- LB-03 rollback boundary: restore the LB-02 snapshot for overlapping code and retain prior modules; remove the added engagement/event/inbox interfaces, fixtures, migration, and verification artifacts. No GitHub operations or commits.
- LB-03 boundary is recoverable in the local Git directory as `lado-b/lb03.patch` against LB-02; its alternate-index tree is `3b513b5203d11f92c5de758cdd2c14e4ee4f13a9`. The active staged tree remains LB-01.
- LB-04 source is implemented and independently verified locally; it remains unstaged. Venue-local showtimes drive Now Showing and simulated booking. Profile exposes booking history and role-protected management for movies, events, showtimes, and rooms. No payments or ticket fulfillment.
- LB-04 proof: MySQL 8.4.13 fresh migration and repeatable seed, backend clean install/typecheck/build, final Japa 13/13 in `America/Monterrey`; Flutter lockfile/format/analyze and 17/17 tests. Two concurrent member sessions for one seat got one confirmation and one conflict; a mixed request rolled back entirely and left its otherwise free seat available. The parent reproduced the live Dart smoke against the final compiled backend. Local disposable services were stopped.
- LB-04 correction: independent fixture reimport reproduced TMDB bypassing scheduled film date protection; fixed using the shared movie lock and preservation of scheduled release date/year. Final regression and all 13 API tests independently passed. Unscheduled dates still refresh.
- LB-04 pending: no native mobile run, hosted CI or live authorized TMDB. LB-04 rollback boundary: restore LB-03 snapshot in overlapping files and remove the new cinema/admin/booking interfaces, migrations, fixtures, docs and test helpers; no prior committed code changed.
- LB-05 source is implemented locally and unstaged: three fictional scripted stations with ordered programs, bundled original Flite narration and a no-audio transcript fallback, soundtrack notes, and authenticated YOUR FREQUENCY ranking with explainable shared-genre reasons, global and station-filtered.
- LB-05 proof (implementation session): MySQL 8.4.13 migration and repeatable seed, backend Japa 15/15 in `America/Monterrey` and production build, Flutter 20/20, structurally valid WAVs, and materially different recommendations for two fictional accounts through the compiled local API.
- LB-05 correction: YOUR FREQUENCY kept stale results after saving or reviewing a recommended title in its detail. `onMovie` now completes when the detail route pops and the view reloads for the same account; retry buttons no longer return a Future from `setState`. Observed RED (compile) then GREEN; Flutter format clean, analyze clean, 21/21 tests. Backend not re-run for this frontend-only correction.
- LB-05 pending: native audio listening on a device, hosted CI, and instructor confirmation before claiming the PLUS. LB-05 rollback boundary: remove discovery API/UI modules, radio migration/seed/assets, docs and tests; restore LB-04 snapshot in overlapping files.
- Next source work unit: LB-06. Commits remain pending the delivery topology decision. No GitHub operations or commits.
- The Engram mirror topic is `odd/lado-b/tasks`; recreate neither tracker nor scope on resume.
