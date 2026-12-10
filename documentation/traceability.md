# Requirement traceability

Maps the 20 core requirements in section 3 of the UTD Unit III MOVIES APP brief
(dated 11/11/2026) to this repository. Requirement names are paraphrased.

**Status key:** Met = implemented and covered by an observed automated check ·
Partial = implemented, but part of the evidence or scope is open · Open = the
required work or evidence is not yet complete.

**Evidence base:** the [test report](test-report.md) and
[release checklist](release-checklist.md) contain dated historical observations,
including Android 28/29 with one partial at `758a29b`, a later signed-release
radio check, and a reported hosted CI success for `758a29b`. These are not a
fresh run at `d6c102f`. The checklist still calls for a full real-catalog device
re-run, trailer verification and iOS regression. The team plan reports a later
live catalog; its production state has not been independently queried here.
Backend tests are in `backend/tests/functional/`, Flutter tests in `frontend/test/`.

**Evidence labels:** implemented means source exists on this baseline;
historical means a dated report records an earlier observation; pending means
the current baseline or required evidence has not been verified; another branch
means work exists outside this baseline; instructor approval is a separate gate.

## Core requirements

| # | Requirement | API | Flutter screens | Automated tests | Status and gaps |
| --- | --- | --- | --- | --- | --- |
| 1 | Team identity: name, logo, colors, type | none | Shell, theme, brand mark, Credits ([identity](identity.md)) | `widget_test.dart` (shell, large text, wide rail) | **Partial.** Brand, palette and fonts are implemented. Natalia reports an expanded Figma prototype; final visual review, manual traversal and device comparison remain pending. Review [screen inventory](screen-inventory.md) and real captures before closing. |
| 2 | Flutter app connected to AdonisJS 6 | `GET /health` | Home status, every data screen | `health.spec.ts`, `health_repository_test.dart`, `tool/check_*.dart` | **Partial.** Historical Android and host-side checks are recorded; current real-catalog device regression and iOS remain pending. |
| 3 | REST architecture: routes, requests, middleware, validators, controllers, queries | `backend/start/routes.ts` (all routes) | n/a | Backend functional specs | **Partial.** Routes, controllers, VineJS validators, services and Lucid queries exist. Auth and admin checks run inside controllers (`requireAdmin`) rather than in custom route middleware; only the throttle uses limiter middleware. |
| 4 | Now showing: poster, classification, synopsis, details | `GET /movies`, `GET /movies/:id` | Movies → Now Showing, Movie details | `catalog.spec.ts`, `cinema.spec.ts`, `accounts_catalog_test.dart` | **Met.** Films, posters and synopses come from TMDB via `catalog:sync` (bundled SAMPLE data when no token); a missing poster shows a labeled placeholder. Evidence: `real_catalog.spec.ts`, `attribution_test.dart`. |
| 5 | Upcoming releases: dates, trailers, countdown | `GET /movies/upcoming` | Movies → Upcoming, details with "days until release" and trailer link | `catalog.spec.ts`, `accounts_catalog_test.dart` | **Partial.** Dates and countdown are tested. Trailer links open in YouTube; the external launch is not tested on a device. |
| 6 | Cinema events: festivals, premieres, marathons, special screenings | `GET /events`, `GET /events/:id`, `POST /events` (admin) | Cinema events, Event details | `engagement.spec.ts`, `engagement_test.dart` | **Met.** All four types are supported; seeded events are generic, clearly simulated and name no real film (`simulated_programme.spec.ts`). |
| 7 | Registration, login, logout | `POST /auth/register`, `/auth/login`, `/auth/logout` | Profile (Sign in / Create account / Sign out) | `accounts.spec.ts`, `accounts_catalog_test.dart` | **Partial.** Token revocation is tested; historical Android session restoration is recorded. Repeat current regression and verify iOS. |
| 8 | Profiles and preferences | `GET/PATCH /users/me` | Profile (display name, genres, Save profile) | `accounts.spec.ts`, `accounts_catalog_test.dart` | **Met.** |
| 9 | Search by title, year, genre | `GET /movies/search?q=&year=&genreId=` | Movies → Archive filters | `catalog.spec.ts`, `accounts_catalog_test.dart` | **Met.** |
| 10 | Add, view, remove favorites | `GET/POST /favorites`, `DELETE /favorites/:id` | Movie details toggle, Favorites | `engagement.spec.ts`, `engagement_test.dart` | **Met.** `DELETE` uses the favorite ID, not the movie ID. |
| 11 | Reviews and ratings | `GET /movies/:id/reviews`, `POST /reviews` | Movie details → Write a review | `engagement.spec.ts`, `engagement_test.dart` | **Met.** One review per member and film; rating 1–5. |
| 12 | Genre classification and filtering | `GET /genres`, `genreId` filter | Archive and Upcoming filters, Profile genres | `catalog.spec.ts` | **Met.** |
| 13 | Cinema branches and simulated locations | `GET /cinemas` | Showtimes (Cinema filter) | `cinema.spec.ts` | **Met.** Two fictional cinemas and rooms with simulated showtimes for real now-playing films (`showtimes:generate`). No map. |
| 14 | Showtimes by date | `GET /showtimes?date=&movieId=&cinemaId=` | Showtimes (date picker, Clear date) | `cinema.spec.ts`, `cinema_test.dart` | **Met.** Dates use the venue's time zone. |
| 15 | Seat selection and simulated booking | `GET /showtimes/:id/seats`, `POST /reservations`, `GET /reservations/me` | Choose seats, Reservation confirmed, Reservations | `cinema.spec.ts` (concurrent and mixed-seat), `cinema_test.dart`, `check_cinema.dart` | **Met.** Transaction plus unique seat index. No payment, hold or cancellation by design. |
| 16 | In-app notifications for releases and events | `GET /notifications`, `PATCH /notifications/:id` | Notifications inbox (bell) | `engagement.spec.ts`, `engagement_test.dart` | **Met.** In-app only; no push service. |
| 17 | Admin panel: movies, events, screenings, rooms | `/admin/summary`, `/admin/{movies,events,showtimes,rooms}` (CRUD) | Profile → Cinema management | `cinema.spec.ts`, `cinema_test.dart`, `check_cinema.dart` | **Met.** Admin role is assigned only by `node ace admin:promote`. |
| 18 | Route protection, passwords, permissions, validation | 401/403/409/422 on private and admin routes; login and register throttles | Guest prompts, admin-only entry | `accounts.spec.ts`, `engagement.spec.ts`, `cinema.spec.ts`, `cinema_test.dart` | **Met.** Scrypt hashes, hashed opaque tokens, VineJS. See the npm audit note in the [test report](test-report.md). |
| 19 | GitHub branches, commits, collaboration | n/a | n/a | n/a | **Open.** `origin/main` history inspected at `d6c102f` has one author. Remote branches `origin/feat/backend-hardening` and `origin/feat/hybrid-search-ui` contain commits by other authors; they are not evidence of merged PRs. Natalia published seven documentation commits on `docs/natalia-design-documentation`; [PR #3](https://github.com/dierez00/lado-b/pull/3) is draft and had 2/2 successful checks and no conflicts when created. Teammate review and sufficient collaboration evidence remain pending; recheck CI on the final head. See [contributions](contributions.md). |
| 20 | Diagrams, API docs, DB docs, manual, evidence | Postman collections | n/a | All suites | **Partial.** [ERD](erd.md), [API examples](api-examples.md), [user manual](user-manual.md) and contracts exist. Historical Android evidence is recorded; real-catalog device re-run, iOS and linked screenshots remain pending. Verify validator and middleware evidence for the final baseline. |

## Exclusive PLUS

| Item | Detail |
| --- | --- |
| Module | YOUR FREQUENCY (explainable recommendations) with ON AIR live internet stations and scripted station IDs |
| Status | **Candidate. Instructor confirmation is PENDING.** The brief says the teacher assigns the PLUS; do not claim it for grading until confirmed. |
| API | `GET /recommendations?stationId=`, `GET /radio/stations`, `GET /radio/stations/:id/program`, `GET /movies/:id/soundtracks` |
| Screens | For You (YOUR FREQUENCY), ON AIR, Station recommendations |
| Tests | `discovery.spec.ts` (exact scores, reasons, station filter, caller-only data), `discovery_test.dart`, `check_discovery.dart` |
| Evidence | The tracker reports different results for two fictional profiles; the checklist records a historical Android radio run. Repeat the candidate PLUS demonstration on the final baseline. |
| Fit to brief | Matches the "Smart recommendations" row (favorites, genres, ratings, personalized differences). The brief lists no radio module; ON AIR is additional presentation. |

## Brief endpoints versus this API

All 20 endpoints in section 5 of the brief exist. `GET /movies` returns the
Now Showing shelf (released films with a future published screening), not the
whole archive; the archive is `GET /movies/search`. Extra routes: notifications,
`/movies/:id/reviews`, `/showtimes/:id/seats`, `/admin/*`, `/radio/*` and
`/recommendations`.

## Submission items (section 12)

| Item | Status |
| --- | --- |
| Source and structure (`frontend`, `backend`, `documentation`, `README.md`) | Present |
| Example environment without secrets (`backend/.env.example`) | Present |
| Migrations, seed data, ER diagram | Present ([ERD](erd.md)) |
| API endpoints and HTTP evidence | Present (Postman collections, live smoke checks) |
| Screenshots, validator and middleware evidence | Open: screenshots not captured |
| PLUS demonstration and test results | Test results present; demo pending [rehearsal](release-checklist.md) |
| Individual commit history | Open: additional authors have commits on remote branches; Natalia's seven documentation commits are published in draft [PR #3](https://github.com/dierez00/lado-b/pull/3); other members' merged contributions and team review remain to be evidenced |
| 20-minute presentation | Pending rehearsal |

## Work on other branches (not included in this baseline)

As of the fetched refs inspected on 2026-12-10, `origin/feat/backend-hardening`
contains route auth/admin middleware, hybrid catalog work and dependency fixes;
`origin/feat/hybrid-search-ui` contains search UI work. They are not part of
`origin/main` at `d6c102f`. Do not mark requirement 3 complete or document the
hybrid UI as released until integration and evidence are confirmed.
