# Release checklist and demo rehearsal

Use this page to record real runs. Every box below is **unchecked**: no device
run, hosted CI run, live TMDB import or instructor confirmation has been
observed. Do not tick a box without a recorded result.

## Pending external evidence

| Item | Status | Owner action |
| --- | --- | --- |
| Android device or emulator regression | PENDING | Run section A |
| iOS device or simulator regression | PENDING | Run section B (needs Xcode) |
| Hosted GitHub Actions CI | PENDING | Push is not done; run the workflow after the owner pushes |
| Live TMDB import | PENDING | Needs an authorized token in `backend/.env` only |
| Instructor confirmation of the PLUS (YOUR FREQUENCY) | PENDING | Ask before claiming it for grading |
| Individual team contributions and formal submission | PENDING | Per the brief, section 8 and 12 |

## Run record

| Field | Value |
| --- | --- |
| Date | |
| Commit | |
| Device and OS (Android) | |
| Device and OS (iOS) | |
| Backend reachable at | |
| Tester | |

Setup: follow the [README](../README.md). Seed the database, then create one
member and one admin (`node ace admin:promote EMAIL`). Android emulator uses
`10.0.2.2:3333`; a USB phone uses `adb reverse tcp:3333 tcp:3333`.

## Mandatory flows (run on Android and iOS)

Mark each cell PASS, FAIL (note the defect) or N/A.

| # | Flow | Expected result | Android | iOS |
| --- | --- | --- | --- | --- |
| 1 | Launch with API down | Retry offered, no crash | | |
| 2 | Launch with API up | Home shows ready status | | |
| 3 | Register | Signed in; profile shows email and role member | | |
| 4 | Close and reopen the app | Session restored (secure storage) | | |
| 5 | Sign out, sign in | Works; wrong password shows a generic error | | |
| 6 | Edit profile and genres | Persist after restart | | |
| 7 | Movies: Now Showing, Upcoming, Archive | Lists load; empty and error states readable | | |
| 8 | Search by title, year, genre, sort | Results match filters | | |
| 9 | Movie detail | Synopsis, classification, countdown on upcoming films | | |
| 10 | Trailer link | Opens in YouTube or browser; unavailable case shows message | | |
| 11 | Guest favorite | Asks to sign in, then saves | | |
| 12 | Favorite and unfavorite | Toggle works with no error snackbar; list updates | | |
| 13 | Review | One per film; rating 1 to 5; appears publicly | | |
| 14 | Events and event detail | Four types visible | | |
| 15 | Notifications | Items listed; opening marks read | | |
| 16 | Showtimes by cinema and date | Venue-local times | | |
| 17 | Seat selection and booking | Confirmation; appears in Reservations | | |
| 18 | Seat conflict (second device or API) | Message shown; free seats kept | | |
| 19 | Admin: CRUD movie, event, room, showtime | Each saves; protected change refused | | |
| 20 | Member cannot see Cinema management | Entry absent; API returns 403 | | |
| 21 | ON AIR: pick station, Play introduction | Audible clip; transcript readable | | |
| 22 | Switch station or tab while playing | Audio stops | | |
| 23 | Background the app while playing | Audio stops | | |
| 24 | For You with two profiles | Different results; reasons shown | | |
| 25 | Station recommendations | Filtered to station genre | | |
| 26 | Large text and small phone | No overflow; labels readable | | |
| 27 | Screen reader (TalkBack / VoiceOver) | Tabs, buttons, seats announced | | |
| 28 | Rotate or tablet width | Layout adapts | | |
| 29 | Release/profile build | Refuses non-HTTPS `API_BASE_URL` | | |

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
| No blocking mandatory-flow defects on Android | | | |
| No blocking mandatory-flow defects on iOS | | | |
| Demo rehearsed within 20 minutes | | | |
| Instructor confirmed the PLUS | | | |
