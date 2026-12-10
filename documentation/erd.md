# Entity-relationship diagram

Covers eight migrations in `backend/database/migrations/`: 22 application
tables (Adonis's schema bookkeeping tables are excluded). The seventh creates
`radio_streams`; the eighth alters existing tables. Engine is InnoDB. Mermaid
types are simplified; the migrations are authoritative for lengths, unsigned
integers, nullability, defaults and indexes. The Lucid `User` model maps users;
other modules use Lucid query services rather than an ORM model per table.

```mermaid
erDiagram
  users ||--o{ auth_access_tokens : "has sessions"
  users ||--o{ user_preferences : prefers
  genres ||--o{ user_preferences : "preferred by"
  movies ||--o{ movie_genres : classified
  genres ||--o{ movie_genres : classifies
  users ||--o{ favorites : saves
  movies ||--o{ favorites : "saved in"
  users ||--o{ reviews : writes
  movies ||--o{ reviews : receives
  users ||--o{ notification_reads : reads
  notifications ||--o{ notification_reads : "read by"
  cinemas ||--o{ rooms : has
  rooms ||--o{ seats : contains
  movies ||--o{ showtimes : "screened in"
  rooms ||--o{ showtimes : hosts
  users ||--o{ reservations : books
  showtimes ||--o{ reservations : "booked for"
  reservations ||--o{ reservation_seats : holds
  seats ||--o{ reservation_seats : "claimed as"
  genres ||--o{ radio_stations : themes
  radio_stations ||--o{ radio_streams : provides
  radio_stations ||--o{ radio_segments : schedules
  movies |o--o{ radio_segments : features
  soundtracks |o--o{ radio_segments : plays
  movies ||--o{ movie_soundtracks : has
  soundtracks ||--o{ movie_soundtracks : "noted on"

  users {
    int id PK
    string email UK
    string display_name
    string password_hash
    enum role "member or admin"
    timestamp created_at
    timestamp updated_at
  }
  auth_access_tokens {
    int id PK
    int tokenable_id FK
    string type
    string name "nullable"
    string hash
    text abilities
    timestamp created_at "nullable"
    timestamp updated_at "nullable"
    timestamp last_used_at "nullable"
    timestamp expires_at
  }
  genres {
    int id PK
    string name UK
    int tmdb_id UK
  }
  movies {
    int id PK
    int tmdb_id UK
    string title
    text synopsis
    string classification
    smallint runtime_minutes
    date release_date
    smallint release_year
    string poster_url
    string trailer_url
    decimal catalog_rating
    decimal popularity
    enum listing "now_playing, upcoming, or null"
    datetime synced_at
    datetime retired_at
    timestamp created_at
    timestamp updated_at
  }
  movie_genres {
    int movie_id PK, FK
    int genre_id PK, FK
  }
  user_preferences {
    int user_id PK, FK
    int genre_id PK, FK
  }
  favorites {
    int id PK
    int user_id FK
    int movie_id FK
  }
  reviews {
    int id PK
    int user_id FK
    int movie_id FK
    tinyint rating "CHECK 1 to 5"
    text body
  }
  events {
    int id PK
    string seed_key UK
    string title
    text description
    enum type "festival premiere marathon special-screening"
    datetime starts_at
    string venue
  }
  notifications {
    int id PK
    enum kind "event or release"
    int source_id "event or movie id, no FK"
    string title
    datetime created_at
  }
  notification_reads {
    int user_id PK, FK
    int notification_id PK, FK
    timestamp read_at
  }
  cinemas {
    int id PK
    string name UK
    string city
    string time_zone
  }
  rooms {
    int id PK
    int cinema_id FK
    string name
    tinyint row_count
    tinyint seats_per_row
  }
  seats {
    int id PK
    int room_id FK
    string row_label
    tinyint seat_number
  }
  showtimes {
    int id PK
    string seed_key UK
    int movie_id FK
    int room_id FK
    datetime starts_at
    boolean published
  }
  reservations {
    int id PK
    int user_id FK
    int showtime_id FK
    datetime created_at
  }
  reservation_seats {
    int reservation_id PK, FK
    int seat_id PK, FK
    int showtime_id FK
    int room_id FK
  }
  radio_stations {
    int id PK
    string slug UK
    string name
    string frequency
    string tagline
    int genre_id FK
  }
  radio_streams {
    int id PK
    int station_id FK
    string provider
    string stream_url
    string homepage_url
    int priority
    boolean active
  }
  soundtracks {
    int id PK
    string slug UK
    string title
    string credit
  }
  movie_soundtracks {
    int movie_id PK, FK
    int soundtrack_id PK, FK
  }
  radio_segments {
    int id PK
    int station_id FK
    int position
    string title
    text transcript
    string asset_key
    int movie_id FK
    int soundtrack_id FK
    boolean feature_by_genre
  }
```

## Migrations

| File | Tables |
| --- | --- |
| `1760000000000_create_users` | `users` |
| `1760000001000_create_auth_access_tokens` | `auth_access_tokens` |
| `1760000002000_create_catalog` | `genres`, `movies`, `movie_genres`, `user_preferences` |
| `1760000003000_create_engagement` | `favorites`, `reviews`, `events`, `notifications`, `notification_reads` |
| `1760000004000_create_cinema` | `cinemas`, `rooms`, `seats`, `showtimes`, `reservations`, `reservation_seats` |
| `1760000005000_create_radio` | `radio_stations`, `soundtracks`, `movie_soundtracks`, `radio_segments` |
| `1760000006000_create_radio_streams` | `radio_streams` |
| `1760000007000_add_real_catalog` | `movies.listing`, `movies.synced_at`, `movies.retired_at`, `radio_segments.feature_by_genre`; adds the 19 TMDB genres, adopting older local rows by name |

## Integrity rules worth knowing

| Rule | Mechanism |
| --- | --- |
| One favorite and one review per member and film | Unique `(user_id, movie_id)` |
| Rating between 1 and 5 | Check constraint on `reviews.rating` |
| One announcement per source | Unique `(kind, source_id)` on `notifications`; `source_id` points to an event or movie by convention, not by foreign key |
| Read state is per member | Composite key `(user_id, notification_id)` |
| No duplicate screening | Unique `(room_id, starts_at)` on `showtimes` |
| One stream priority and segment position per station | Unique `(station_id, priority)` and `(station_id, position)`; stream and segment station FKs cascade on station deletion |
| A seat is booked once per screening | Unique `(showtime_id, seat_id)` on `reservation_seats` |
| Seat, screening and reservation agree on one room and screening | Composite foreign keys `(reservation_id, showtime_id)`, `(showtime_id, room_id)` and `(seat_id, room_id)` |
| Passwords and tokens are never stored raw | `password_hash` (Scrypt) and token `hash` |
| Cascades are explicit | `ON DELETE CASCADE` removes a user's tokens, preferences, favorites and reads, a movie's genre links, favorites and reviews, a room's seats, and a reservation's seats. Reservations, showtimes, rooms and soundtrack links are otherwise restricted, so a user with bookings or a booked screening cannot simply be deleted. |
| Stored instants are UTC; venue-local display uses `cinemas.time_zone` | Application logic |

## Cardinality, optional data and recommendation inputs

- `movie_genres`, `user_preferences`, `movie_soundtracks` and
  `notification_reads` are composite-primary-key junctions. Favorites and
  reviews instead have their own `id` and unique `(user_id, movie_id)` pairs.
- Each stream and segment belongs to one station; a segment's movie and
  soundtrack are nullable and use `ON DELETE SET NULL`. A station references
  one genre. `notifications.source_id` is polymorphic by convention and is not
  a database foreign key.
- `reservation_seats` uses primary key `(reservation_id, seat_id)` plus the
  three composite foreign keys listed above. A reservation is created with
  seats by application logic; the database schema alone does not enforce a
  minimum number of child rows. Each seat/showtime pair is unique.
- YOUR FREQUENCY has no recommendation-result table: the service derives a
  ranked response from preferences, favorites, reviews, movie genres and
  optionally a station's genre. Instructor approval of it as PLUS is pending.

## Type and constraint reference

`id` primary keys use auto-incrementing integers. Foreign keys and integer
identifiers in the migrations are unsigned. Important sized columns include
user email `varchar(254)`, display name `varchar(100)`, movie title
`varchar(255)`, poster/trailer URLs `varchar(512)`, stream provider
`varchar(120)` and stream/homepage URLs `varchar(300)`. Movie rating is
`decimal(3,1)` and popularity is `decimal(12,3)`; movie catalog data such as
release date, runtime and TMDB identifiers can be null. `radio_streams.active`
defaults to true; `radio_segments.feature_by_genre` defaults to false.
Refer to the migrations for every column's exact type and nullability.
