# Favorites, reviews, events, and notifications

The movie detail has public reviews and a private favorite action. If a guest
tries to save a film or write a review, the app resumes that action after sign-in.
The profile links to Favorites, and Home links to the public cinema program.
The notifications button opens a private inbox: tapping an item marks it read
for the current member and opens its movie or event.

## Try the local program

Apply the migrations and run `node ace db:seed` as described in the
[project setup](../README.md). The fictional program covers festivals,
premieres, marathons, and special screenings. The seed publishes announcements
for those events and for dated future releases. Running it again does not
duplicate the program or reset previously read announcements.

## API contract

Collections return `data` and `meta: {page, perPage, total}`. Use `page`
(default 1) and `perPage` (default 20, max 50). Private reads and actions require an
AdonisJS bearer token. They derive account ownership from the token, not the
request body or URL. See the [Postman collection](postman/lado-b-engagement-events.postman_collection.json)
for request templates with local-only variables.

| Access and operation | Contract |
| --- | --- |
| `GET /favorites` | Private; accepts optional `movieId` for one film. Items contain a favorite `id` and the catalog `movie`. |
| `POST /favorites` | Private; `{movieId}`. Returns 201 when added or 200 with the same favorite when already saved. |
| `DELETE /favorites/:id` | Private; delete a favorite by favorite ID. Returns 204, or 404 if it does not exist or belongs to another member. |
| `GET /movies/:id/reviews` | Public; newest first. Each review contains only `displayName`, `rating`, and `body`. |
| `POST /reviews` | Private; `{movieId, rating, body}`. Rating is an integer from 1–5, body is 1–2,000 characters after trimming. Returns 201 or 409 if the caller already reviewed that film. |
| `GET /events` and `GET /events/:id` | Public program or detail. Event fields: `id`, `title`, `description`, `type`, `venue`, `startsAt` (UTC ISO timestamp). The app renders dates in the device's time zone. |
| `POST /events` | Admin only; `{title, description, type, venue, startsAt}`. Type is `festival`, `premiere`, `marathon`, or `special-screening`. Use an ISO date and time with a UTC offset. Events are not linked to a cinema, so the admin form picks a date and time in the administrator's device time zone, the same zone the program shows, and sends the UTC instant. A new event returns 201; a retry with the same title, type, venue, and time returns the existing event with 200. |
| `GET /notifications` | Private; newest first. Items contain `id`, `kind` (`event` or `release`), `sourceId`, `title`, `createdAt`, and caller-specific `read`. |
| `PATCH /notifications/:id` | Private; marks the item read for the caller and returns 204, even if marked before. No body is needed. Unknown announcements return 404. |

Guest writes return 401, a member trying to publish an event returns 403, and
invalid fields return 422 using the existing error envelope. Administration
does not include a new role-assignment route; public registration still creates
members only. See the [management contract](cinema-booking.md) for role-protected update and deletion.

## Persistence and retry rules

MySQL enforces one favorite and one review per user/movie. An announcement is
unique by `(kind, source_id)`; publishing an event or importing a future release
updates its announcement inside the same transaction as the source change.
Reimporting the same release keeps its announcement ID and read history. If an
import removes the future-release date, it retires that announcement. When a
later management feature deletes a source, it must retire its announcement in
the same transaction. There is no timed background cleanup or push service.

Read timestamps live separately under `(user_id, notification_id)`. Opening
an item does not duplicate the timestamp or mark another user's item read.
The app scopes each private screen to its original account and discards
in-flight private responses from an earlier session.

## Verification

From `frontend/`, use the production mobile repositories against a seeded
local test API:

```sh
dart run tool/check_engagement.dart http://127.0.0.1:3333
```

The smoke check verifies both accounts, favorites, a public review, the four
event types, and private inbox read state. It creates fictional records in
the database and revokes the test tokens on exit. Native device and live TMDB
calls are outside this local evidence.

### Observed locally

- Clean Node install, type check, migration, repeatable seed, and production
  build passed. All nine API tests passed on disposable MySQL 8.4.13, including
  cross-account isolation, duplicate writes, admin-only publication, and release
  announcement reimport. The suite also passed with a non-UTC Node time zone.
- Flutter lockfile check, format, analysis, and all 14 tests passed. The tests
  include resuming a guest favorite after sign-in, hiding stale private state,
  and marking an inbox item read before opening its event.
- The live Dart harness passed against the compiled backend using the seeded
  MySQL instance. No mobile device, external TMDB, or hosted CI run was used.
