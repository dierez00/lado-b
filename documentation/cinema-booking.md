# Cinema, simulated reservations, and management

Browse **Movies → Now Showing**, open a film, then choose **View showtimes**.
Filter by date and cinema or open any upcoming screening. The seat map and
**Seat list** represent the same selection. Sign in to confirm, then open
**Profile → Reservations** to find the reference. Nothing is charged and no
ticket is issued.

The local seed adds two fictional cinemas, rooms, seats, and scheduled films
over the next few venue-local days. Re-seeding does not overwrite an existing
screening or release a reserved seat. A screening only counts toward Now Showing
when it is published, starts in the future, and its film is already released.

## API and example requests

Catalog and showtime timestamps use this contract: stored instants and
`startsAt` are UTC; `date` and the returned `localDate`/`localTime` refer to the
venue's IANA time zone. The returned local fields are the ones to display in
showtime and booking views; the phone's time zone does not shift those labels.

| Operation | Access and response |
| --- | --- |
| `GET /cinemas` | Public. Cinema ID, name, city, `timeZone`, and room IDs/names. |
| `GET /showtimes?movieId=&cinemaId=&date=YYYY-MM-DD` | Public. Optional filters combine; only future published screenings. Pagination uses `page` and `perPage`, default 20/max 50. |
| `GET /showtimes/:id/seats` | Public. Current screening and ordered grid rows; seats have `id`, `row`, `number`, `label`, and `available`, never account or reservation identity. |
| `POST /reservations` | Member bearer. Send `{"showtimeId":5,"seatIds":[7,8]}` using IDs read from the API. `201` returns the reference ID, screening, seats, UTC creation time, and `simulated:true`. |
| `GET /reservations/me` | Member bearer. Caller-owned history only. Optional `showtimeId` plus standard pagination for confirmation recovery. |
| `GET /admin/summary` | Admin bearer. Counts of movies, events, showtimes, rooms, and simulated reservations. |
| `GET/POST /admin/{movies,events,showtimes,rooms}` | Admin bearer. Read lists (paginated) or create resources. The original admin `POST /events` also remains valid. |
| `PATCH/DELETE /admin/{movies,events,showtimes,rooms}/:id` | Admin bearer. Save editable fields or delete records that have no protected dependencies. Returns `200` or `204`. |

Successful responses use `data` and pagination `meta`. An unauthenticated
private request returns `401`; only administrators can call management
operations (`403` for members). During booking a bad seat, duplicate input
seat ID, or past start is rejected with `422`; an unavailable showtime is
`404`; seats already claimed give `409 SEATS_UNAVAILABLE`. A protected delete
or update gives `409 RESOURCE_IN_USE`.

The [Postman collection](postman/lado-b-cinema-booking.postman_collection.json)
has runnable requests. Keep all bearer tokens in local Postman variables.
The management write payloads use these fields:

- Movie: `title`, optional `synopsis`, `classification`, `runtimeMinutes`,
  `releaseDate` (YYYY-MM-DD), `releaseYear`, and `genreIds`. Supplying a release
  date derives its year; blank date with a supplied year is supported.
- Event: `title`, `description`, `type`, `venue`, and `startsAt`.
- Room: `cinemaId`, `name`, `rowCount` (1–12), and `seatsPerRow` (1–16).
- Showtime: `movieId`, `roomId`, `startsAt`, and `published`. `startsAt` is
  either a local wall-clock time without an offset, for example
  `2030-02-25T19:00`, which is resolved in the selected room's cinema IANA time
  zone, or an ISO time with an explicit offset, such as
  `2030-02-25T19:00:00-06:00`. A local time that does not exist (clocks move
  forward) is refused with `NONEXISTENT_LOCAL_TIME`; one that happens twice
  (clocks move back) with `AMBIGUOUS_LOCAL_TIME`. The app sends local times.
- Event `startsAt` requires an explicit offset (the app sends a UTC instant).
  A screening is unique per room and start instant; this is not a full
  overlapping-runtime schedule optimizer.

## Booking integrity

The request locks the showtime, checks availability and venue membership,
and writes the reservation and all seats in one MySQL transaction. The named
unique index prevents the same seat being confirmed twice for one showtime.
Composite foreign keys tie each seat to its parent reservation's showtime and
guarantee that the seat and showtime belong to the same room.

Seat claims are ordered by ID. On a conflict the client refreshes inventory,
keeps selections that remain available, and does not auto-resubmit. If a remote
response was lost, the client searches the caller's history for the exact
screening and seat set; if that lookup fails it offers a status check rather
than another write. This is simulated, permanent booking; no holds, payment,
cancellation, or ticket fulfillment are part of this slice.

## Use the management screens

1. Register the intended account as usual.
2. From a trusted backend shell on this instance, run
   `node ace admin:promote YOUR_REGISTERED_EMAIL`.
3. Sign in again. **Profile → Cinema management** opens Movies, Events,
   Showtimes, and Rooms. No HTTP route assigns administrative roles, no
   admin credentials are seeded, and the server checks the role on every action.

Rooms are initially created with a numbered seat layout. Scheduled rooms
cannot change venue or layout, scheduled films cannot be deleted or re-dated,
and a screening with reservations cannot be changed or deleted. Movie and
event metadata updates or deletions synchronize their announcements within the
same database transaction. The local administrative console does not mutate
live TMDB content.

## Verification

Use the compiled API with a disposable, migrated, seeded MySQL instance:

```sh
cd frontend
dart run tool/check_cinema.dart http://127.0.0.1:3333
```

The script registers two disposable accounts, reads venue-local schedules,
submits competing writes, verifies the mixed-seat rollback and private history,
and checks that members cannot view management. It leaves a simulated booking
and revokes its access tokens; run only against test data.

### Observed locally

- Node 22.22.3 dependency install, type check, migration, production build, and
  13/13 API tests passed against MySQL 8.4.13. The suite used
  `TZ=America/Monterrey` and separately checked a late Tijuana screening.
- Competing member sessions returned one confirmation and one conflict;
  mixed-seat rollback left the other seat free and did not create a partial
  reservation. Direct cross-showtime and cross-room seat inserts were rejected. A fixture TMDB reimport refreshed
  metadata without moving a film that already had a scheduled screening.
- Re-seeding preserved screening and reservation-seat counts. The trusted
  promotion command changed the test account's management response from 403
  to 200 without changing its password.
- Flutter lockfile, format, analyzer, and 17/17 tests passed. The Dart smoke
  against the compiled API verified the same booking and account boundaries.
- No native device, hosted CI, or external TMDB was exercised.
