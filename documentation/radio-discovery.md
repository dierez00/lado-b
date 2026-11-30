# ON AIR and YOUR FREQUENCY

**ON AIR** is scripted cinematic radio, not a live broadcast. Choose a station,
press **Play introduction**, or read the transcript without audio. Each station
has a local spoken introduction; entries link to ordinary film details and
fictional soundtrack notes. **YOUR FREQUENCY** uses the signed-in member's
preferences, favorites, and ratings to rank the same catalog. It is the team's
candidate PLUS; instructor assignment is still unconfirmed.

## Start with the local demo

1. Run the normal [local setup](../README.md), including `node ace db:seed`.
2. Open **ON AIR**. Select **Orbital Signal**, **After Dark**, or **House Lights**.
   Start playback manually. Changing stations, leaving the tab, or sending the
   app to the background stops audio.
3. Open **For You** and sign in. A profile with no usable genre signals sees
   **Popular picks**, not personalized matches. Set different genres on two
   demo profiles in **Profile**, then return to **For You** and compare.
4. In **ON AIR**, select **Recommendations from this station** to limit the
   candidates to the active station's genre. A film can be recommended without
   a soundtrack note or playable clip.

The radio seed depends on the preceding catalog seed for its films and genres.
Re-seeding reuses station, segment, and soundtrack identities instead of
appending duplicate rows. It requires no TMDB key or streaming service.

## API contract

| Operation | Access and behavior |
| --- | --- |
| `GET /radio/stations` | Public. Station IDs, names, fictional FM labels, taglines, and genre IDs/names. |
| `GET /radio/stations/:id/program` | Public. A station plus ordered segments. Each includes a transcript, optional bundled `assetKey`, optional linked movie, and optional fictional soundtrack metadata. A missing station is `404`. |
| `GET /movies/:id/soundtracks` | Public. Titles and credits attached to a film. An existing film may have no notes; an unknown film is `404`. |
| `GET /recommendations?stationId=` | Member bearer; optional station ID. Returns `data.mode` (`popular` or `personalized`), nullable `data.stationId`, and up to 20 `data.items`. Each item contains the ordinary movie payload, nullable `score`, and nullable `reason`. Unknown stations are `404`, invalid IDs `422`, unauthenticated requests `401`. |

A personalized reason contains `kind`, `genre: {id, name}`, and readable `text`.
A popular result has null scores/reasons; the app does not infer a preference
from it. The server uses the bearer identity, never a supplied user ID, and
marks the private response `Cache-Control: no-store`.

The [Postman collection](postman/lado-b-radio-discovery.postman_collection.json)
uses local variables for the movie/station IDs and member bearer token.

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
