# ON AIR and YOUR FREQUENCY

**ON AIR** plays a real internet radio stream for each station (see
[Live streams](#live-streams-and-attribution)) and keeps the scripted
introductions as optional **station IDs**. Choose a station, press **Listen
live**, or read a transcript without audio. Entries link to ordinary film details
and fictional soundtrack notes. **YOUR FREQUENCY** uses the signed-in member's
preferences, favorites, and ratings to rank the same catalog. It is the team's
candidate PLUS; instructor assignment is still unconfirmed.

## Start with the local demo

1. Run the normal [local setup](../README.md), including `node ace db:seed`.
2. Open **ON AIR**. Select **Orbital Signal**, **After Dark**, or **House Lights**
   and press **Listen live** (the tab never starts audio by itself). Playback
   continues across tabs and in the background with a mini player above the
   navigation and notification or lock-screen controls. Selecting another
   station while one plays retunes; **Stop** ends playback.
3. Open **For You** and sign in. A profile with no usable genre signals sees
   **Popular picks**, not personalized matches. Set different genres on two
   demo profiles in **Profile**, then return to **For You** and compare.
4. In **ON AIR**, select **Recommendations from this station** to limit the
   candidates to the active station's genre. A film can be recommended without
   a soundtrack note or playable clip.

Segments carry no film of their own. Those flagged `feature_by_genre` name
`{film}` in the transcript, and the program endpoint fills it with the station
genre's best now-playing films in popularity order (any released film of that
genre, or "the film of the week", when none is playing). Real films carry no
score credits, so `soundtrack` is `null` and `/movies/:id/soundtracks` is empty
for them; the bundled intro clips described the old fictional films and are no
longer referenced. Re-seeding reuses station and segment identities instead of
appending duplicate rows. It requires no TMDB key or streaming service.

## API contract

| Operation | Access and behavior |
| --- | --- |
| `GET /radio/stations` | Public. Station IDs, names, fictional FM labels, taglines, genre IDs/names, and `streams`: the active third-party streams by priority (`provider`, `streamUrl`, `homepageUrl`, all HTTPS). |
| `GET /radio/stations/:id/program` | Public. A station (with its `streams`) plus ordered segments. Each includes a transcript, optional bundled `assetKey`, optional linked movie, and optional fictional soundtrack metadata. A missing station is `404`. |
| `GET /movies/:id/soundtracks` | Public. Titles and credits attached to a film. An existing film may have no notes; an unknown film is `404`. |
| `GET /recommendations?stationId=` | Member bearer; optional station ID. Returns `data.mode` (`popular` or `personalized`), nullable `data.stationId`, and up to 20 `data.items`. Each item contains the ordinary movie payload, nullable `score`, and nullable `reason`. Unknown stations are `404`, invalid IDs `422`, unauthenticated requests `401`. |

A personalized reason contains `kind`, `genre: {id, name}`, and readable `text`.
A popular result has null scores/reasons; the app does not infer a preference
from it. The server uses the bearer identity, never a supplied user ID, and
marks the private response `Cache-Control: no-store`.

The [Postman collection](postman/lado-b-radio-discovery.postman_collection.json)
uses local variables for the movie/station IDs and member bearer token.

## Live streams and attribution

Stations map to public HTTPS streams, verified on 2026-11-30 (200, `audio/mpeg`,
ICY metadata). Seeded from `backend/resources/radio_program.json` into
`radio_streams` (station, provider, stream URL, homepage URL, priority, active);
the seeder refuses non-HTTPS URLs and re-seeding is idempotent.

| Station | Primary | Backups |
| --- | --- | --- |
| Orbital Signal | [SomaFM Deep Space One](https://somafm.com/deepspaceone/) | [SomaFM Space Station Soma](https://somafm.com/spacestation/) |
| After Dark | [Film-Radio on laut.fm](https://laut.fm/filmradio) | [SomaFM The Dark Zone](https://somafm.com/darkzone/) |
| House Lights | [Classic FM Movies](https://www.classicfm.com/movies/) | [ClassicNL Soundtracks](https://www.classic.nl/), [1.FM Movie Soundtracks Hits](https://www.1.fm/station/moviesoundtrack) |

App behavior:

- **Failover.** The app tries the streams in priority order. A stream that does
  not start within 10 s, errors, ends, or stays rebuffering for 10 s is
  replaced by the next one. When none works it shows an error with **Retry**
  (which starts again from the primary). There is no connectivity probe: an
  offline phone fails every stream and sees "Check your connection".
- **Now playing** comes from ICY metadata when the stream sends it; otherwise the
  station name is shown.
- **Attribution.** The live panel, mini player and notification say "Streaming
  <provider>"; the panel and **Credits** link to the provider's homepage. The UI
  states that LADO B does not own or host the stream.
- **Background.** One shared `just_audio` player runs behind
  `just_audio_background` (foreground media service, notification and lock-screen
  controls). It supports a single player, which is why station IDs use the same
  player. Android 13+ asks for the notification permission when playback starts;
  playback still works if it is denied. A pause from the notification ends the
  live session (live radio does not pause).
- **Release builds and resource shrinking.** `audio_service` looks its
  notification icons up by name at runtime, which the Android resource shrinker
  cannot see. `frontend/android/app/src/main/res/raw/keep.xml` keeps them;
  without it the release build never started the foreground service (LB-07.3a).
  A test guards the file.
- **Tuner and station navigation.** ON AIR shows an FM tuner (87.5 to 108 MHz).
  Each station has a marker at its fictional FM label. Drag the needle (the
  frequency shows while dragging) and release to snap to the nearest station, or
  tap a marker. Previous and next buttons beside the tuner, a horizontal swipe on
  the station panel, and previous/next in the mini player move along the dial.
  **The dial wraps** (next after the last station is the first), so previous and
  next are always enabled with two or more stations. When a station is live,
  every one of these retunes; otherwise it only changes the station shown, and
  nothing plays until **Listen live**. The tuner is a screen-reader slider: its
  value reads "Orbital Signal, 88.7 FM"; increase and decrease go to the next and
  previous station.
- **Notification previous/next.** The player queue holds the live stream between
  the previous and next station's primary stream, so the media notification and
  lock screen show previous/next. just_audio prepares queue items lazily, so the
  neighbours cost no network. Pressing a button is turned into a retune (the
  player is paused, then `LiveRadio.skip` starts that station with its own
  failover). If the player instead reaches the end of the live stream on its own
  (`autoAdvance`), the app treats it as a dropped connection and fails over to
  the next stream of the same station, never to another station.
- **Station ID.** Playing a scripted introduction stops the live stream first
  (simplest correct behavior with one player); tune in again afterwards.
  Transcripts are unchanged.
- **Provider terms.** The app only plays the public stream URL. It does not
  record, re-stream, strip station IDs or advertising, or modify the audio. Each
  provider's terms apply and the owner must find them acceptable before release;
  an unavailable or withdrawn stream falls back to its backup.

## How the ranking works

For every genre on a film, add **3** for an explicit preference, **2** for
each saved film sharing that genre, and **rating − 3** for each reviewed film
sharing it. Sum the member's weights over a candidate's unique genres and
exclude films the member already saved or rated. Restrict station results to
that station's genre without changing the member's signal weights.

Personalized candidates need positive scores. Sort by score descending,
popularity descending, then film ID ascending. Reasons select the strongest
positive individual signal from a shared genre that contributes positively
overall. Ties prefer an explicit preference, then a favorite, then a review,
then the lower genre ID. A negative-only profile or station with no qualifying
titles shows an empty matched list rather than a mislabeled popular fallback.

## Audio provenance and boundaries

The three WAVs use original LADO B scripts in
`backend/resources/radio_program.json`, synthesized offline using Flite 2.2
and the stock CMU US SLT synthetic voice. They do not imitate a named person,
use real broadcasters' audio, or contain commercial music. Soundtrack titles
and credits in the demo are fictional notes, not included recordings.

- The [Flite project](https://github.com/festvox/flite) supplies the
  synthesizer. Package notices from the local distribution are retained in
  `frontend/assets/radio/FLITE-NOTICE.txt` and registered in the app licenses.
- The client maps only three recognized keys to bundled WAVs through
  [just_audio](https://pub.dev/packages/just_audio). The API cannot specify an
  arbitrary URL or a file path to load. If playback is absent or fails, the
  transcript and linked film stay usable. No external audio links are seeded.
- To regenerate on a workstation with Flite's stock CMU US SLT libraries
  installed, use `python3 frontend/tool/build_radio_audio.py`. The
  `--verify` variant checks existing files without loading Flite. The app
  only bundles the generated WAVs and notices; playback does not load Flite.

## Verify against the compiled local API

```sh
cd frontend
dart run tool/check_discovery.dart http://127.0.0.1:3333
```

The smoke script reads three station programs and their soundtrack notes,
verifies a transcript-only entry, creates two contrasting profiles, checks
their reasons and station filtering, and revokes the disposable tokens.
Run it against a seeded disposable MySQL instance only.

### Observed locally

- Node clean install, typecheck, MySQL 8.4.13 migration and repeatable seed,
  production build, and 15/15 API tests passed with `TZ=America/Monterrey`.
  Repeat seeding retained 3 stations, 4 segments, and 4 soundtrack links.
- Flutter lockfile, format, analysis, and 20/20 tests passed. Fake-player tests
  covered manual playback, station-change/exit interruption, a delayed load,
  retry, and a transcript-only fallback. A session-switch test verified
  isolation of pending station recommendations.
- The Dart discovery smoke passed against the compiled API with two member
  profiles. All three generated files passed the structural WAV check:
  mono 16-bit PCM at 16 kHz, 8.15–8.69 seconds, non-silent and non-clipping.
- Audible playback on a native device, hosted CI, and live TMDB were not run.
- Live streams (2026-11-30): backend `radio_streams` migration, idempotent seed
  and `streams` payload tested with Japa; Flutter tests with fake audio cover
  failover order, all-fail error and retry, retune on station switch, now
  playing, the mini player and stop. The debug and release APKs compile with the
  background-audio manifest. Real playback, the notification and the lock screen
  were not run on a phone; checklist flows 21 to 23 need a re-run.
