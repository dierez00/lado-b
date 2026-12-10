# Accounts and film catalog

Guests can search the archive, browse upcoming releases and open film details.
Members can create accounts, sign in and out, and save their own display name
and preferred genres. Now Showing includes released films with a future published local screening.

Films come from `node ace catalog:sync` (TMDB now-playing and upcoming lists for
`TMDB_REGION`, default `MX`, in `TMDB_LANGUAGE`, default `en-US`; idempotent
upserts by `tmdb_id`; official YouTube Trailer, then Teaser). Without a TMDB token,
`node ace catalog:sync --fixtures` loads clearly labelled SAMPLE data (see the
[project setup](../README.md)). Only one sync runs at a
time: a MySQL named lock makes a second one skip with a warning and exit 0, so a
deploy and the daily cron never overlap. The old fictional films are retired by the sync:
their unbooked showtimes, favorites, reviews and fictional score notes are
removed, and a film that has a booked showtime is kept but hidden (`retired_at`)
so no reservation is ever deleted. TMDB genres map to local genres by TMDB id, else
by name ("Science fiction" became "Science Fiction", keeping its id and the
members' preferences). The app labels missing posters, trailers, classifications,
and dates rather than inventing them. This product uses the TMDB API but is not
endorsed or certified by TMDB.

## API contract

Successful requests return `data`, with `meta: {page, perPage, total}` on paginated
movie shelves. Errors return `error: {code, message, details?}`. Only auth entry
points return raw tokens; auth and profile responses use `Cache-Control: no-store`.

| Access and operation | Contract |
| --- | --- |
| `POST /auth/register` | `{email, displayName, password}` → 201 `{data: {account, token}}`. Password length 12–128. Email trimmed and lowercased; existing account returns 409. The role is always `member`. |
| `POST /auth/login` | `{email, password}` → 200 with the same session shape; incorrect password and absent account both receive the same 401. |
| `POST /auth/logout` | Bearer token required; 204 revokes only that token. |
| `GET /users/me` | Bearer token required; 200 `{data: {id, displayName, email, role, preferredGenreIds}}`. |
| `PATCH /users/me` | Bearer token required; send optional `displayName` and `preferredGenreIds`. A supplied list replaces preferences; an empty list clears them. Duplicates collapse; unknown genres return 422 and do not commit any profile changes. |
| `GET /genres` | Public list of internal genre IDs and names. |
| `GET /movies/search` | Public archive; combines literal partial `q`, exact `year`, and `genreId` when supplied. Also returns `suggestions` (see [hybrid search](#hybrid-search)). |
| `POST /movies/import` | Public, 20 per minute per address. `{tmdbId}` → 201 (imported) or 200 (already stored), with the same body as `GET /movies/:id`. An unknown or adult film returns 404; 503 `CATALOG_UNAVAILABLE` when TMDB fails or `TMDB_TOKEN` is not set. |
| `GET /movies/upcoming` | Same filters. Only dated films after today's calendar date in Mexico City. Default order is earliest release. |
| `GET /movies` | Now Showing: already released films with at least one future published local screening. |
| `GET /movies/:id` | Public movie detail by local ID; unknown local ID returns 404. |

Movie lists accept `page` (default 1), `perPage` (default 20, max 50), and
`sort=popularity\|release\|rating`. Search defaults to popularity. The service
breaks sort ties by local ID. A release-date sort puts unknown dates last.
Movies expose `id`, `title`, `source` (`local` or `tmdb`), `genres`, and nullable
`synopsis`, `classification`, `runtimeMinutes`, `releaseDate` (ISO date),
`releaseYear`, `posterUrl`, `trailerUrl`, `catalogRating`, and
`daysUntilRelease`. The countdown is zero for today and past release dates;
an unknown date returns null.

The [Postman collection](postman/lado-b-accounts-catalog.postman_collection.json)
includes public reads and templates for accounts. Set a disposable email,
password and bearer token in local Postman variables; do not export real values.

## Hybrid search

The catalog holds only the films TMDB lists as current or upcoming, so a title
search also looks for older ones. `GET /movies/search` asks TMDB when `q` has at
least two characters, the local search finds fewer than five films, and all of them
are on the first page. `year` and `genreId` narrow the suggestions too.

`data` and `meta` hold only local films, exactly as before. TMDB films come in a
separate list of at most ten, which is empty when there is nothing to add:

```json
{
  "data": [],
  "meta": { "page": 1, "perPage": 20, "total": 0 },
  "suggestions": [{
    "id": null, "tmdbId": 238, "title": "The Godfather", "synopsis": "...",
    "releaseYear": 1972, "posterUrl": "https://image.tmdb.org/t/p/w500/....jpg",
    "catalogRating": 8.7, "source": "tmdb"
  }]
}
```

To open a suggestion, use its `id` with `GET /movies/:id` when it has one: the film
is already stored, under a title the local search did not match. When `id` is null,
send `POST /movies/import` with its `tmdbId` and use the film that it returns.

A search never fails because of TMDB: without `TMDB_TOKEN`, after a four-second
timeout, or after 30 such searches in a minute from one address, `suggestions` is empty.
Equal searches share one TMDB answer for ten minutes. An imported film joins the
archive, and Upcoming when its release date is in the future, but importing it does
not notify members.

## Security and persistence

- AdonisJS Auth verifies Scrypt-hashed passwords and stores only hashes of
  opaque tokens. Access tokens last seven days. Registration and login are
  throttled at eight and twelve requests per minute respectively, per address
  in the single API process. Use a shared limit store and trusted proxy
  configuration if deploying multiple processes behind a proxy.
- Flutter stores tokens using Keychain or Android secure storage, scoped
  to the configured API origin. It drops expired tokens after a 401,
  preserves them during transient restore failures, and requests server-side
  revocation before clearing a still-valid session. Mobile release builds
  require HTTPS. Android secure storage requires API 24+.
- `auth_access_tokens` belongs to `users`; the `user_preferences` composite
  key enforces one row per user/genre. `movie_genres` joins internal IDs.
  `movies.tmdb_id` is nullable and unique. The app and the API identify a movie
  by its local ID; only search suggestions and their import use the TMDB ID.
  Apart from those, the service reads catalog requests from MySQL.

## Optional TMDB import

Set an authorized bearer token as `TMDB_TOKEN` in the protected backend
environment. Then pass one to 20 positive TMDB IDs to the Ace command:

```sh
cd backend
node ace tmdb:import 550 278
```

This example documents the command; a live import is not required to run
the fictional demo. The importer only performs this operation when explicitly
invoked. A failing film does not stop the rest of the batch and the command
exits nonzero if any film failed. Reimporting preserves the local movie ID,
refreshes source metadata, and replaces the film's genre associations
transactionally. A validated response prefers Mexico theatrical then limited
release dates and never borrows another country's certification. It presents
only an official YouTube trailer when available. A scheduled film keeps its
local release date and year on reimport while other metadata refreshes. The app does not send TMDB
credentials or query the TMDB API directly; [hybrid search](#hybrid-search) goes
through the API.

Credits use TMDB's [approved Alt short logo](https://www.themoviedb.org/about/logos-attribution)
and its non-endorsement notice. The original logo asset is bundled unmodified.

## Verification

Use MySQL for the API tests, not an in-memory substitute. Tests cover registration,
hash and token storage, invalid credentials, rate limiting, authorization and
revocation, preferences, combined filters, future countdown, and TMDB fixture
ingestion and reimport. The live Dart script exercises the mobile repositories
against the seeded API; it does not prove device secure storage or a native APK.
No actual TMDB API request or mobile device run is recorded for this slice.

### Local results

- Backend: clean install, type check, and production build passed. All five API
  tests passed against disposable MySQL 8.4.13. Migration and fictional seed
  succeeded.
- Frontend: lockfile check, format check, analyzer, and 11 Flutter tests passed.
- The local Dart smoke test reached the compiled API and verified registration,
  a persisted profile and genre, seeded archive/detail/countdown, and revocation.
