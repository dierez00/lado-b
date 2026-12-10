# Flutter app and experience (team member C)

## Objective

Close the Flutter items of team member C in the team plan: search for older films through the hybrid search, and clear loading, empty and offline states in catalog, showtimes and radio.

## Scope

- In: hybrid search suggestions in the catalog search (`suggestions` from `GET /movies/search`, `POST /movies/import` when a suggestion is opened); a shared state view for loading, empty and offline/error; applying it to catalog, movie detail, showtimes and ON AIR; widget tests for each new screen behavior.
- Out: new ON AIR narrations (no licensed TTS tool or recording is available yet; tracked as a follow-up), es-MX localization (waits for the instructor's decision).

## Constraints

- The backend contract lives in `documentation/accounts-catalog.md`, "Hybrid search" (PR `feat/backend-hardening`). The app must keep working against `main`, where `suggestions` is absent: a missing field means no suggestions.
- UI copy stays in English. Test data uses `example.invalid`.
- Effective TDD: off (no project TDD configuration; see `lado-b.md`). Checks: `dart format --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test` with Flutter 3.50.1.

## Tasks

- [x] **C-01 — Hybrid search UI.** Parse `suggestions`, show them under local results as "More from TMDB", open a stored suggestion by id and import an unstored one before opening it, with errors for 404, 429 and 503. Route: delegated direct (writer touches repository, view and tests).
- [x] **C-02 — Loading, empty and offline states.** One shared state widget, used by catalog, movie detail, showtimes and ON AIR; a failed "load more" keeps the loaded items. Route: delegated direct.

## Acceptance

- Widget tests cover: suggestions shown, opening a stored and an unstored suggestion, import failure message, no suggestions when the field is absent, and the offline state with retry on each screen touched.
- All Flutter checks pass. The phone checklist run is pending for team member A or the author.

## Progress

- Branch `feat/hybrid-search-ui` from `main` (`d6c102f`).
- C-01 and C-02 done. Checks on Flutter 3.50.1: `dart format --set-exit-if-changed` 0 changed, `flutter analyze` no issues, `flutter test` 60/60 (51 before plus 9 in `test/states_and_search_test.dart`).
- Offline wording appears only for `ApiFailure.network` (timeout or no connection), not for every failure without a status code.
- Pending: phone checklist run; TMDB suggestions against the real API once `feat/backend-hardening` is merged.
- Next: ON AIR narrations (C-03) once a recording or a licensed voice is chosen; es-MX after the instructor decides.
- Review follow-ups: a malformed suggestion is skipped instead of failing the search; import 404, 429 and 503 messages are tested. The stale showtimes error was not reachable (filters are disabled while paging), so the code only documents it. `flutter test` 63/63.
