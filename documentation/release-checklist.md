# Release checklist and demo rehearsal

Use this page to record real runs. Only observed results are recorded; do not
tick a box without one. Android was exercised on a physical phone on
2026-11-30 (see the run record); iOS, live TMDB and instructor confirmation are
still unobserved.

## Pending external evidence

| Item | Status | Owner action |
| --- | --- | --- |
| Android device or emulator regression | PASS with one partial — 28 of 29 flows PASS on a physical phone; flow 10 (opening a trailer link) is now testable once the catalog comes from a real `catalog:sync` | Re-run flow 10 (and the 29 flows, LB-07.4) against the synced catalog |
| iOS device or simulator regression | PENDING | Run section B (needs Xcode) |
| Hosted GitHub Actions CI | PASS — run 46372491041 on `main` (`758a29b`), success in 1m34s | Keep green on later pushes |
| Live TMDB catalog sync | PENDING | Set `TMDB_TOKEN` in `backend/.env` only (or as a Railway variable), run `node ace catalog:sync && node ace showtimes:generate`, and record the summary line |
| Instructor confirmation of the PLUS (YOUR FREQUENCY) | PENDING | Ask before claiming it for grading |
| Individual team contributions and formal submission | PENDING | Per the brief, section 8 and 12 |

## Run record

| Field | Value |
| --- | --- |
| Date | 2026-11-30 |
| Commit | `758a29b` (debug APK, arm64 only; profile APK for flow 29) |
| Device and OS (Android) | LG V60 ThinQ (LM-V600), Android 13 (API 33), USB |
| Device and OS (iOS) | Not run |
| Backend reachable at | `http://127.0.0.1:3333` via `adb reverse`; disposable MySQL 8.4.13, seeded, `TZ=America/Monterrey` |
| Tester | Project owner's phone, driven over `adb` (UI Automator reads, input taps) |

Fictional test accounts were used (`member1@example.invalid`, promoted to admin
for flow 19, and `member2@example.invalid`). The full debug APK (165 MB) did not
fit on the test phone; build with `--target-platform android-arm64
--split-per-abi` (97 MB) when storage is tight.

Setup: follow the [README](../README.md). Seed the database, then create one
member and one admin (`node ace admin:promote EMAIL`). Android emulator uses
`10.0.2.2:3333`; a USB phone uses `adb reverse tcp:3333 tcp:3333`.

## Mandatory flows (run on Android and iOS)

Mark each cell PASS, FAIL (note the defect) or N/A.

| # | Flow | Expected result | Android | iOS |
| --- | --- | --- | --- | --- |
| 1 | Launch with API down | Retry offered, no crash | PASS — "Service unavailable" with Try again; no crash | |
| 2 | Launch with API up | Home shows ready status | PASS — Try again → "Service connected" | |
| 3 | Register | Signed in; profile shows email and role member | PASS — signed in; profile shows email. Note: role is not displayed to members | |
| 4 | Close and reopen the app | Session restored (secure storage) | PASS — force-stop and relaunch restored the session | |
| 5 | Sign out, sign in | Works; wrong password shows a generic error | PASS — wrong password: "Email or password is incorrect."; correct one signs in | |
| 6 | Edit profile and genres | Persist after restart | PASS — Mystery and Science fiction persisted across restart | |
| 7 | Movies: Now Showing, Upcoming, Archive | Lists load; empty and error states readable | PASS — all three shelves load (Archive 5, Upcoming 2, Now Showing 3) | |
| 8 | Search by title, year, genre, sort | Results match filters | PASS — title "Orbit", year 2026, genre Drama; Drama results match the API | |
| 9 | Movie detail | Synopsis, classification, countdown on upcoming films | PASS — release date, classification B, runtime, "18 days until release" | |
| 10 | Trailer link | Opens in YouTube or browser; unavailable case shows message | PARTIAL — "No official trailer is available." shown on the old fictional seed. Now testable: after a live `catalog:sync`, open a film with a trailer and confirm YouTube opens; sample-data trailer keys are placeholders and will not play | |
| 11 | Guest favorite | Asks to sign in, then saves | PASS — guest tap asked to sign in; favorite saved after sign-in | |
| 12 | Favorite and unfavorite | Toggle works with no error snackbar; list updates | PASS — on/off/on with no error snackbar; Favorites list updated | |
| 13 | Review | One per film; rating 1 to 5; appears publicly | PASS — 4/5 review public; second attempt: "You already reviewed this movie." | |
| 14 | Events and event detail | Four types visible | PASS — Festival, Premiere, Marathon and Special screening; detail opens | |
| 15 | Notifications | Items listed; opening marks read | PASS — 6 items; opening one changes Unread → Read and opens the film | |
| 16 | Showtimes by cinema and date | Venue-local times | PASS — cinema and date filters; times labelled venue local | |
| 17 | Seat selection and booking | Confirmation; appears in Reservations | PASS — B3 and B4 confirmed; listed in Reservations | |
| 18 | Seat conflict (second device or API) | Message shown; free seats kept | PASS — C1 taken via API meanwhile: "Some seats were just taken. We kept the available choices."; B5 stayed free | |
| 19 | Admin: CRUD movie, event, room, showtime | Each saves; protected change refused | PASS — created movie, room, showtime and event; edited a movie; deleted an event; deleting a film with screenings refused. Note: start times must be typed as ISO with UTC offset | |
| 20 | Member cannot see Cinema management | Entry absent; API returns 403 | PASS — no Cinema management entry; `GET /admin/movies` returned 403 | |
| 21 | ON AIR: pick a station, **Listen live** | The real internet stream plays within about 10 s; "LIVE", now playing (ICY title or station name) and "Streaming <provider>" with a working link; Android asks for notification permission on API 33+; **Station ID** clip plays and stops the stream | PASS (2026-11-30, signed release vs Railway) — live stream with ICY title; owner confirmed needle drag snaps, lock-screen controls, notification next/previous and stop | |
| 22 | Switch station (chips, drag the tuner needle and release, tap a marker, previous/next buttons, swipe the panel), switch tabs, and use the mini player (including previous/next) while playing | The needle shows the frequency while dragging and snaps to the nearest station; the dial wraps; switching station retunes; tab changes keep playing; the mini player above the navigation shows station and now playing; **Stop** ends audio and hides it; with the primary stream unreachable the backup plays, and with all unreachable an error with Retry appears | PASS (2026-11-30) — station switching retunes live; playback continues across tabs as designed | |
| 23 | Background the app and use the lock screen or notification | Audio continues for at least 2 minutes after Home and with the screen off (release build: the media notification is present and the session is active, LB-07.3a); the notification shows the station with Previous, Next and Stop, and Previous/Next switch station; Stop ends playback and clears the notification | PASS (2026-11-30) — after HOME: foreground service, session PLAYING (state 3), AudioTrack started at +60 s; owner confirmed locked-screen playback | |
| 24 | For You with two profiles | Different results; reasons shown | PASS — different first pick, set and reasons for the two profiles; saved film excluded | |
| 25 | Station recommendations | Filtered to station genre | PASS — Orbital Signal → Science fiction only; After Dark → Mystery only | |
| 26 | Large text and small phone | No overflow; labels readable | PASS — system font 130 % (maximum): owner checked Home, Movies, details, Profile; seat map (8 per row) scrolls horizontally to A8. Note: the eighth seat is off-screen with only a clipped icon as a hint; the Seat list toggle is the accessible alternative | |
| 27 | Screen reader (TalkBack / VoiceOver) | Tabs, buttons, seats announced | PASS — owner ran TalkBack: tabs, Profile buttons, seats and admin form fields announced with their names ("edit box, Movie title") | |
| 28 | Rotate or tablet width | Layout adapts | PASS — owner rotated Movies, Profile and ON AIR to landscape and back; no overflow, navigation stayed visible | |
| 29 | Release/profile build | Refuses non-HTTPS `API_BASE_URL` | PASS — profile build with `http://` discarded the origin and never used it. Note: message reads "Start the local API", which misleads for a configuration error | |

Release signing for Android distribution is not configured; it needs a
non-debug keystore from the owner.

## Pre-demo checks (day before)

- [ ] `git status` clean; branch and commit recorded above
- [ ] Fresh database: migrate and seed ([README](../README.md))
- [ ] Backend and Flutter checks pass ([test report](test-report.md))
- [ ] Admin and two member accounts prepared, using fictional data
- [ ] Phone and laptop on the same network or `adb reverse` set up
- [ ] Sound on and volume tested for ON AIR
- [ ] Postman collections imported with local variables
- [ ] No `.env`, token or personal data visible on screen
- [ ] Backup: screen recording of the full flow

## 20-minute rehearsal script

Timing follows section 13 of the brief. Rehearse twice and record actual times.

| Time | Segment | Show | Run 1 | Run 2 |
| --- | --- | --- | --- | --- |
| 0:00-3:00 | Team, identity, problem | Brand mark, palette ([identity](identity.md)), the "every story has another side" idea | | |
| 3:00-8:00 | Core functions | Register, preferences, Now Showing, search, favorite, review, events, notification, showtimes, seat booking | | |
| 8:00-12:00 | Technical tour | Route list, one controller and validator, middleware or guard, [ERD](erd.md), booking transaction and unique seat index, Postman call, test report | | |
| 12:00-17:00 | PLUS | ON AIR station, two profiles in For You, ranking reasons, station filter; state that instructor confirmation is pending | | |
| 17:00-20:00 | Questions and defense | Each member explains one part; be ready for a small live query or code change | | |

Backup answers to prepare:

| Likely question | Where to look |
| --- | --- |
| How is double booking prevented? | `backend/app/services/reservations.ts`, [cinema contract](cinema-booking.md) |
| How is the ranking computed? | `backend/app/services/recommendations.ts`, [radio contract](radio-discovery.md) |
| How are passwords and tokens stored? | [accounts contract](accounts-catalog.md), Security section |
| Where is each requirement? | [traceability](traceability.md) |
| What is not proven yet? | Pending table at the top of this page |

## Sign-off

| Gate | Result | Date | Who |
| --- | --- | --- | --- |
| No blocking mandatory-flow defects on Android | PASS — no blocking defect; minor usability notes in flows 3, 19, 26 and 29 | 2026-11-30 | Project owner with Claude Code over adb |
| No blocking mandatory-flow defects on iOS | | | |
| Demo rehearsed within 20 minutes | | | |
| Instructor confirmed the PLUS | | | |
