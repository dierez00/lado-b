# Flutter screen inventory for Figma review

Baseline: `docs/natalia-design-documentation`, based on `origin/main` at
`d6c102f`. This is a source-code inventory, not a device test or a frame-by-frame
verification of the [Figma file](https://www.figma.com/design/0j9LDEyLqJQqYUAyIe7Gcy).
Routes below are user navigation paths, not named URL routes: the app uses
`MaterialPageRoute` and the shell's selected destination.

## Reported prototype progress and remaining review

Natalia reports that the five original concepts—HOME, MOVIES, ON AIR,
YOUR FREQUENCY and MOVIE DETAILS—were preserved, and that the expanded file now
includes 24 additional editable screens, four reusable components and 79
navigation connections. It uses the Flutter palette and Barlow Condensed and
Source Sans 3. These figures come from the reported Figma work and have not
been independently verified in this documentation update.

Map the individual frames and connections to the source inventory below during
the final visual review. Manual traversal of the prototype and comparison with
the application on a device are still pending. A Figma frame is a prototype,
not a real application screenshot or evidence of a successful device run.
Actual captures remain to be supplied and verified separately; requirements 1,
19 and 20 are not automatically complete because the prototype was expanded.

| Screen / path | Implementation | Function and main components | States to represent or review |
| --- | --- | --- | --- |
| Home | `frontend/lib/app.dart` | Brand mark, service status, links to Movies, events, ON AIR and Profile; shared navigation and Credits | Connected, unavailable, retry, API misconfiguration; narrow bar / wide rail |
| Movies → Now Showing / Upcoming / Archive | `features/catalog/catalog_view.dart`, `catalog_controller.dart` | Shelf selector, movie cards; Archive/Upcoming filters for title, year, genre and sort | Loading, empty shelf/filter result, error/retry, pagination, poster fallback |
| Movie detail | `features/catalog/catalog_view.dart` | Synopsis, classification, release/countdown, trailer, reviews, favorite, soundtrack notes, showtimes | Missing trailer/poster, loading/error, guest sign-in, favorite/review outcomes |
| Profile → Sign in / Create account | `features/accounts/profile_view.dart` | Email/password form, display name on registration, visibility toggle; guest sign-in prompt | Validation, busy, account error, success; checking session |
| Profile → member / admin | `features/accounts/profile_view.dart` | Display name, email, role, genre chips, Favorites, Reservations, Sign out; admin entry | Genre loading/empty/retry, save feedback, session error; member vs admin |
| Profile → Favorites | `features/engagement/engagement_pages.dart` | Paginated saved films and detail navigation | Empty, loading, retry, session change |
| Movie detail → Write a review | `features/catalog/catalog_view.dart`, `features/engagement/` | Rating and review submission | Guest prompt, validation, duplicate review, success/error |
| Home → Cinema events → event detail | `features/engagement/engagement_pages.dart` | Event list and detail with date, venue and description | Empty, loading, error/retry, pagination |
| Bell → Notifications | `features/engagement/engagement_pages.dart` | Inbox, read/unread and linked film/event | Sign-in, empty, loading, error/retry, pagination |
| Movie detail → View showtimes | `features/cinema/cinema_pages.dart` | Cinema and date filters, screening list, venue-local times | Cinema load error, no showtimes, loading, retry, more screenings |
| Showtime → Choose seats → confirmation | `features/cinema/cinema_pages.dart` | Accessible seat map or row-by-row seat list, simulated confirmation | Available/taken/selected, loading, conflict, uncertain result, success; no payment |
| Profile → Reservations | `features/cinema/cinema_pages.dart` | Paginated reservation history | Guest, empty, loading, error/retry |
| Profile → Cinema management | `features/cinema/admin_pages.dart` | Admin overview, lists and forms for movies, events, rooms and showtimes; confirmation before deletion | Access denied, empty, loading, validation, save/delete errors, protected records |
| ON AIR | `features/discovery/on_air_view.dart`, `fm_tuner.dart`, `live_radio.dart`, `mini_player.dart` | Tuner and station chips, live playback, attribution, program, station navigation and shared mini player | Station loading/empty/error, connecting/live/failure/retry, audio stopped, unavailable intro/stream |
| For You → YOUR FREQUENCY | `features/discovery/frequency_view.dart` | Personalized cards and reasons; profile preferences | Guest prompt, loading, popular fallback, no eligible matches, error/retry |
| ON AIR → Station recommendations | `app.dart`, `features/discovery/frequency_view.dart` | Recommendation view filtered by selected station | Guest, loading, empty, retry |
| Credits / licenses | `frontend/lib/app.dart` | TMDB and stream-provider attribution, licenses | Provider list unavailable; external link behavior |

The `features/` paths above are relative to `frontend/lib/`. Screen-level Figma
coverage and correspondence with these routes and states are pending review.
Ask member A for real device captures of the principal flows and their
empty/error states, with test data only; link them only after verification.
