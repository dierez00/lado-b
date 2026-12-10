# API examples

Base URL for local runs: `http://127.0.0.1:3333`. Accounts and bookings below are fictional; films come from TMDB (see the note at the end).
Successful responses use `{"data": ...}` (lists add `meta`); errors use
`{"error": {"code", "message"}}`. Contracts live in the per-feature pages.

## Postman collections

Import from `documentation/postman/`. Keep tokens in local Postman variables
and never export real values.

| Collection | Requests | Variables |
| --- | --- | --- |
| `lado-b-foundation` | Health (1) | `baseUrl` |
| `lado-b-accounts-catalog` | Genres, search, import, upcoming, detail, register, login, profile read and update, logout (10) | `baseUrl`, `email`, `password`, `token`, `movieId`, `genreId`, `tmdbId` |
| `lado-b-engagement-events` | Events, favorites, reviews, notifications (10) | `baseUrl`, `token`, `adminToken`, `movieId`, `eventId`, `favoriteId`, `notificationId` |
| `lado-b-cinema-booking` | Cinemas, showtimes, seats, reservations, admin CRUD for movies, events, rooms, showtimes (22) | `baseUrl`, `memberToken`, `adminToken`, `cinemaId`, `movieId`, `showtimeId`, `roomId`, `seatId`, `resourceId`, `localDate`, `startsAt` |
| `lado-b-radio-discovery` | Stations, program, soundtracks, recommendations (5) | `baseUrl`, `stationId`, `movieId`, `memberToken` |

Contract pages: [foundation](foundation.md), [accounts and catalog](accounts-catalog.md),
[engagement and events](engagement-events.md), [cinema and booking](cinema-booking.md),
[radio and recommendations](radio-discovery.md).

## Status codes

| Code | Meaning |
| --- | --- |
| 200, 201, 204 | Success, created, success with no body |
| 401 | Missing, invalid or expired token; also a failed login |
| 403 | Member calling an admin route |
| 404 | Unknown or not-owned resource |
| 409 | Duplicate account or review, `SEATS_UNAVAILABLE`, `RESOURCE_IN_USE` |
| 422 | Validation failure |
| 429 | Login or register throttle |

## Examples

Replace `$TOKEN` with the `token` from login. Use disposable accounts only.

```sh
# Health
curl http://127.0.0.1:3333/health

# Register (password 12 to 128 characters)
curl -X POST http://127.0.0.1:3333/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"email":"ana.demo@example.test","displayName":"Ana Demo","password":"demo-password-123"}'

# Log in
curl -X POST http://127.0.0.1:3333/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"ana.demo@example.test","password":"demo-password-123"}'

# Update preferences (genre IDs from GET /genres)
curl -X PATCH http://127.0.0.1:3333/users/me \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"displayName":"Ana D.","preferredGenreIds":[1,3]}'

# Search the archive
curl 'http://127.0.0.1:3333/movies/search?q=signal&sort=popularity&perPage=5'

# Add a favorite, then a review
curl -X POST http://127.0.0.1:3333/favorites \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"movieId":1}'
curl -X POST http://127.0.0.1:3333/reviews \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"movieId":1,"rating":4,"body":"Great atmosphere."}'

# Showtimes for a date, seats, and a simulated booking
curl 'http://127.0.0.1:3333/showtimes?date=2026-12-05'
curl http://127.0.0.1:3333/showtimes/5/seats
curl -X POST http://127.0.0.1:3333/reservations \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"showtimeId":5,"seatIds":[7,8]}'

# Station-filtered recommendations
curl -H "Authorization: Bearer $TOKEN" \
  'http://127.0.0.1:3333/recommendations?stationId=1'

# Admin: create an event (admin token; offset required in startsAt for events)
curl -X POST http://127.0.0.1:3333/admin/events \
  -H "Authorization: Bearer $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  -d '{"title":"Demo Marathon","description":"Fictional all-night program.","type":"marathon","venue":"Demo Hall","startsAt":"2030-02-25T19:00:00-06:00"}'
```

Movie, genre, showtime and seat IDs depend on your database; read them
from the list endpoints first. Movies, genres, posters and trailers come from
`node ace catalog:sync` (TMDB, or bundled SAMPLE data with `--fixtures`), and
simulated showtimes from `node ace showtimes:generate --days 7`. A film's
`source` is `tmdb`; genre IDs are local, with the TMDB id kept in `genres.tmdb_id`.
The `/radio/stations/:id/program` transcripts name a real film of the station
genre and carry no score credits (`soundtrack` is `null`). The `example.test` addresses are reserved and
never deliver mail.
