# User manual

LADO B is a demo cinema app. Films, posters and trailer links are real and come
from TMDB. Cinemas, showtimes, events and bookings are simulated for
demonstration. Nothing is charged and no ticket is issued. This product uses the
TMDB API but is not endorsed or certified by TMDB (see Credits, the "i" icon).
The screen names below describe the implementation on `origin/main` at
`d6c102f`; catalog content and the availability of an internet stream depend on
the configured backend and network. A local setup may instead use clearly
labeled sample data. Never enter real payment information.

## Navigation

| Tab | Use it to |
| --- | --- |
| Home | Check service status, open the event program, jump to Movies, ON AIR or Profile |
| Movies | Switch between **Now Showing**, **Upcoming** and **Archive** |
| ON AIR | Listen live to a station's internet stream, read its scripted program and play an introduction when audio is available |
| For You | See recommendations ranked for your account |
| Profile | Sign in, edit your profile, open Favorites and Reservations |

The bell in the app bar opens your notifications. The info button opens credits
and licenses.

## Guest

| Task | Steps |
| --- | --- |
| Browse films | **Movies**, then choose a shelf |
| Search | In **Archive** or **Upcoming**, set title, year, genre and sort |
| Read details | Tap a film: synopsis, classification, runtime, trailer link, countdown, reviews |
| Check showtimes | On a film, **View showtimes**; filter by cinema and date |
| Browse events | **Home**, then the event program; tap one for details |
| Listen to ON AIR | **ON AIR**, pick a station, **Listen live**; drag the needle on the tuner, tap a station marker, use the previous and next buttons or swipe the station panel to change station (it wraps around, and it retunes if the radio is on); use the mini player or notification to change station or stop. **Play introduction** is shown only when a segment has supported audio; playing it stops the stream. Current real-catalog program entries without audio show a transcript instead. |

Saving a film or writing a review as a guest asks you to sign in, then
continues the action.

## Member

| Task | Steps |
| --- | --- |
| Register | **Profile**, **Create an account**: email, display name, password of 12 to 128 characters |
| Sign in or out | **Profile**, **Sign in** or **Sign out** |
| Set preferences | **Profile**, choose genres and a display name, **Save profile** |
| Favorite a film | On a film, **Add to favorites**; manage them in **Profile**, **Favorites** |
| Review a film | On a film, **Write a review**: rating 1 to 5 and text. One review per film |
| Book seats | **View showtimes**, open a screening, tap seats (map or **Seat list**), **Confirm simulated reservation** |
| Find a booking | **Profile**, **Reservations** |
| Read notifications | Bell icon; opening an item marks it read and opens its film or event |
| Get recommendations | **For You**; personalized picks can show why they matched. With no signals you see **Popular picks**, which need not have a matching reason |
| Narrow by station | In ON AIR, **Recommendations from this station** |

If someone else takes a seat first, the app refreshes availability and keeps
your other free seats selected. Review them and confirm again.
If the result is uncertain, use **Check reservation status** before retrying;
then look in **Profile → Reservations**. The seat list is an alternative to the
map. Times are displayed in the venue's time zone.

## Administrator

Administrators are created from a trusted backend shell; no screen or API route
grants the role.

1. Register a normal account.
2. In `backend/`, run `node ace admin:promote YOUR_REGISTERED_EMAIL`.
3. Sign in again. **Profile**, **Cinema management** appears.

| Area | Actions |
| --- | --- |
| Overview | Counts of movies, events, showtimes, rooms and simulated reservations |
| Movies | Add, edit, delete. A film with a scheduled screening cannot be deleted or re-dated |
| Events | Add, edit, delete. Pick the date and time in this device's time zone. Publishing creates one notification per event |
| Showtimes | Add, edit, delete, publish. Pick the date and time; they are interpreted in the selected room's cinema time zone, shown under the picker. A screening with bookings is locked |
| Rooms | Add or edit; layout is rows by seats per row. A scheduled room cannot change cinema or layout |

A protected change is refused with the server's message (the API code is `RESOURCE_IN_USE`); remove the dependency first.

## Messages you may see

| Message | Meaning |
| --- | --- |
| Retry or Try again buttons | The API was unreachable or returned an error; check the server and retry |
| "Your session changed" | You signed out or switched accounts; sign in and reopen the screen |
| "Some seats were just taken. We kept the available choices." | Another member booked them first; review the selection and confirm again |
| "No official trailer is available." | The film has no trailer link in the catalog |

For setup, see the [README](../README.md).

## Screenshots and verification still needed

No device captures are linked here yet. Member A is asked to provide actual
captures using fictional test data for sign-in/registration, profile and genre
preferences, the three movie shelves and filters, film details and trailer,
favorites/reviews, events, showtimes, seat selection/confirmation,
reservations, notifications, admin forms, ON AIR and For You. Include
representative loading, empty, offline/error and accessibility states when
available. Add links only after checking the files; do not capture credentials,
tokens or personal data. The [screen inventory](screen-inventory.md) maps the
flows to source files.

The checklist records historical Android runs, not a complete fresh run of
the current real-catalog flow. iOS regression and a complete device re-run are
pending. YOUR FREQUENCY is implemented as recommendations, but its acceptance
as the exclusive PLUS requires instructor confirmation.
