# Requirement traceability

Maps the 20 core requirements in section 3 of the UTD Unit III MOVIES APP brief
(dated 11/11/2026) to this repository. Requirement names are paraphrased.

**Status key:** Met = implemented and covered by an observed automated check ·
Partial = implemented, but part of the evidence or scope is open · Open = not
in the repository.

**Evidence base:** the 2026-11-30 [test report](test-report.md) (backend 15/15,
Flutter 21/21, five live smoke checks) at commit `e0aa852`. No native device,
hosted CI or live TMDB evidence exists. Backend tests are in
`backend/tests/functional/`, Flutter tests in `frontend/test/`.

## Core requirements

| # | Requirement | API | Flutter screens | Automated tests | Status and gaps |
| --- | --- | --- | --- | --- | --- |
| 1 | Team identity: name, logo, colors, type | none | Shell, theme, brand mark, Credits ([identity](identity.md)) | `widget_test.dart` (shell, large text, wide rail) | **Partial.** Original mark, palette and fonts exist. Figma or equivalent prototypes are not in the repository. |
| 2 | Flutter app connected to AdonisJS 6 | `GET /health` | Home status, every data screen | `health.spec.ts`, `health_repository_test.dart`, `tool/check_*.dart` | **Partial.** Host-side repository checks pass; no Android or iOS run observed. |
| 3 | REST architecture: routes, requests, middleware, validators, controllers, queries | `backend/start/routes.ts` (all routes) | n/a | All backend specs; `route_access.spec.ts` covers the middleware | **Met.** Routes, 10 controllers, VineJS validators, services and Lucid queries exist. Named route middleware (`app/middleware/auth_middleware.ts` and `admin_middleware.ts`, registered in `start/kernel.ts`) guards every private route group in `start/routes.ts`; login and register use limiter middleware. |
| 4 | Now showing: poster, classification, synopsis, details | `GET /movies`, `GET /movies/:id` | Movies → Now Showing, Movie details | `catalog.spec.ts`, `cinema.spec.ts`, `accounts_catalog_test.dart` | **Met.** Films, posters and synopses come from TMDB via `catalog:sync` (bundled SAMPLE data when no token); a missing poster shows a labeled placeholder. Evidence: `real_catalog.spec.ts`, `attribution_test.dart`. |
| 5 | Upcoming releases: dates, trailers, countdown | `GET /movies/upcoming` | Movies → Upcoming, details with "days until release" and trailer link | `catalog.spec.ts`, `accounts_catalog_test.dart` | **Partial.** Dates and countdown are tested. Trailer links open in YouTube; the external launch is not tested on a device. |
| 6 | Cinema events: festivals, premieres, marathons, special screenings | `GET /events`, `GET /events/:id`, `POST /events` (admin) | Cinema events, Event details | `engagement.spec.ts`, `engagement_test.dart` | **Met.** All four types are supported; seeded events are generic, clearly simulated and name no real film (`simulated_programme.spec.ts`). |
| 7 | Registration, login, logout | `POST /auth/register`, `/auth/login`, `/auth/logout` | Profile (Sign in / Create account / Sign out) | `accounts.spec.ts`, `accounts_catalog_test.dart` | **Partial.** Token revocation is tested. Native secure storage was not run on a device. |
| 8 | Profiles and preferences | `GET/PATCH /users/me` | Profile (display name, genres, Save profile) | `accounts.spec.ts`, `accounts_catalog_test.dart` | **Met.** |
| 9 | Search by title, year, genre | `GET /movies/search?q=&year=&genreId=`, `POST /movies/import` | Movies → Archive filters | `catalog.spec.ts`, `hybrid_search.spec.ts`, `accounts_catalog_test.dart` | **Met.** The API also suggests older films from TMDB; the app does not show them yet. |
| 10 | Add, view, remove favorites | `GET/POST /favorites`, `DELETE /favorites/:id` | Movie details toggle, Favorites | `engagement.spec.ts`, `engagement_test.dart` | **Met.** `DELETE` uses the favorite ID, not the movie ID. |
| 11 | Reviews and ratings | `GET /movies/:id/reviews`, `POST /reviews` | Movie details → Write a review | `engagement.spec.ts`, `engagement_test.dart` | **Met.** One review per member and film; rating 1–5. |
| 12 | Genre classification and filtering | `GET /genres`, `genreId` filter | Archive and Upcoming filters, Profile genres | `catalog.spec.ts` | **Met.** |
| 13 | Cinema branches and simulated locations | `GET /cinemas` | Showtimes (Cinema filter) | `cinema.spec.ts` | **Met.** Two fictional cinemas and rooms with simulated showtimes for real now-playing films (`showtimes:generate`). No map. |
| 14 | Showtimes by date | `GET /showtimes?date=&movieId=&cinemaId=` | Showtimes (date picker, Clear date) | `cinema.spec.ts`, `cinema_test.dart` | **Met.** Dates use the venue's time zone. |
| 15 | Seat selection and simulated booking | `GET /showtimes/:id/seats`, `POST /reservations`, `GET /reservations/me` | Choose seats, Reservation confirmed, Reservations | `cinema.spec.ts` (concurrent and mixed-seat), `cinema_test.dart`, `check_cinema.dart` | **Met.** Transaction plus unique seat index. No payment, hold or cancellation by design. |
| 16 | In-app notifications for releases and events | `GET /notifications`, `PATCH /notifications/:id` | Notifications inbox (bell) | `engagement.spec.ts`, `engagement_test.dart` | **Met.** In-app only; no push service. |
| 17 | Admin panel: movies, events, screenings, rooms | `/admin/summary`, `/admin/{movies,events,showtimes,rooms}` (CRUD) | Profile → Cinema management | `cinema.spec.ts`, `cinema_test.dart`, `check_cinema.dart` | **Met.** Admin role is assigned only by `node ace admin:promote`. |
| 18 | Route protection, passwords, permissions, validation | 401/403/409/422 on private and admin routes; login and register throttles | Guest prompts, admin-only entry | `accounts.spec.ts`, `engagement.spec.ts`, `cinema.spec.ts`, `cinema_test.dart` | **Met.** Scrypt hashes, hashed opaque tokens, VineJS. See the npm audit note in the [test report](test-report.md). |
| 19 | GitHub branches, commits, collaboration | n/a | n/a | n/a | **Open.** Local branch `feat/lado-b` has 7 commits by one author and has not been pushed. Team contributions, pull requests and hosted CI cannot be evidenced here. |
| 20 | Diagrams, API docs, DB docs, manual, evidence | Postman collections | n/a | All suites | **Partial.** [ERD](erd.md), [API examples](api-examples.md), [user manual](user-manual.md) and contracts exist. App screenshots and device evidence are not captured. |

## Exclusive PLUS

| Item | Detail |
| --- | --- |
| Module | YOUR FREQUENCY (explainable recommendations) with ON AIR live internet stations and scripted station IDs |
| Status | **Candidate. Instructor confirmation is PENDING.** The brief says the teacher assigns the PLUS; do not claim it for grading until confirmed. |
| API | `GET /recommendations?stationId=`, `GET /radio/stations`, `GET /radio/stations/:id/program`, `GET /movies/:id/soundtracks` |
| Screens | For You (YOUR FREQUENCY), ON AIR, Station recommendations |
| Tests | `discovery.spec.ts` (exact scores, reasons, station filter, caller-only data), `discovery_test.dart`, `check_discovery.dart` |
| Evidence | Two fictional profiles receive different results. Native audio playback is not yet heard on a device. |
| Fit to brief | Matches the "Smart recommendations" row (favorites, genres, ratings, personalized differences). The brief lists no radio module; ON AIR is additional presentation. |

## Brief endpoints versus this API

All 21 endpoints in section 5 of the brief exist. `GET /movies` returns the
Now Showing shelf (released films with a future published screening), not the
whole archive; the archive is `GET /movies/search`. Extra routes: notifications,
`/movies/import`, `/movies/:id/reviews`, `/showtimes/:id/seats`, `/admin/*`, `/radio/*` and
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
| Individual commit history | Open: single local author, unpushed |
| 20-minute presentation | Pending rehearsal |
