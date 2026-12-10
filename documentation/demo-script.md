# LADO B: 20-minute demo and individual defense

Draft for rehearsal, based on the instructor's section 13 and the current
four-area team plan. Names for A, B and C and the final demo environment are
pending team confirmation. Present only behaviors observed on the release
candidate; use the [release checklist](release-checklist.md) for recorded runs.
YOUR FREQUENCY is a candidate PLUS, pending instructor confirmation. ON AIR is
the radio experience and is not itself the recommendation algorithm.

| Time | Owner | Demonstration / handoff |
| --- | --- | --- |
| 0:00–3:00 | D · Natalia | Team, problem, brand and design decisions; hand off to core flows. |
| 3:00–8:00 | A | Guest browse, register/sign in, catalog/search, detail, favorite/review, events, showtime and simulated seat booking. State clearly that no real payment or ticket is issued. |
| 8:00–12:00 | B | Flutter/API/MySQL architecture; show a route, validator and authorization implementation, ERD, transactional reservation and one safe local request. Do not describe branch-only middleware as merged. |
| 12:00–17:00 | C | Demonstrate ON AIR controls and attribution; show YOUR FREQUENCY with two fictional profiles, ranking reasons and station filter. Say instructor approval of the PLUS remains pending. |
| 17:00–20:00 | All | Questions, individual explanation and a small requested query or code change if feasible. |

## Natalia's three-minute opening

**0:00–0:40 — Team and problem.** “We are the LADO B team. A film catalog can
tell us what is playing, but discovery is often limited to a poster and a
rating. We wanted to connect practical cinema tasks with a more personal way
to explore stories.” Introduce each member by their confirmed name and role;
do not guess the names of owners of unfinished work.

**0:40–1:30 — Identity.** “LADO B means the other side of a record: another
side of a story. Our line, ‘Every Story Has Another Side,’ connects cinema and
sound. The record-groove and tonearm mark, deep violet background, magenta
accent and radio-inspired controls make that idea recognizable.” Show the mark
and the actual palette in [identity](identity.md). Explain the conceptual
inspiration from María Grever without implying endorsement.

**1:30–2:20 — Design and usability.** “The main navigation keeps Home,
Movies, ON AIR, For You and Profile visible. Large screens use a rail; compact
screens use a bottom bar. The radio tuner can be dragged, but station chips and
previous/next controls offer other ways to select a station. Seat selection also
offers a list.” Show only Figma screens whose correspondence has been checked;
use a real app screen or clearly label a draft if the prototype is incomplete.

**2:20–3:00 — Value and handoff.** “ON AIR lets people explore stations and
their programming; YOUR FREQUENCY offers explainable suggestions based on the
member's activity and preferences. The recommendation feature is our candidate
PLUS, awaiting the instructor's confirmation. The cinema, bookings and events
are simulated; there is no payment.” Hand over to A for the core journey.

## Rehearsal and backup checklist

- [ ] Assign named speakers and a timekeeper; rehearse the handoffs within the
  allotted 20 minutes and record duration and unresolved questions.
- [ ] Record the release commit, app build, device, OS, test date and results;
  complete the applicable [29-flow checklist](release-checklist.md).
- [ ] Prepare fictional member/admin accounts and two distinct recommendation
  profiles; verify their permissions and keep credentials out of the screen.
- [ ] Confirm network, API availability, radio audio, screen sharing, volume,
  charger and external trailer behavior in the authorized demo environment.
- [ ] Capture a dated, labeled local-device walkthrough or screenshots as
  backup; do not create evidence by fabricating a successful live run.
- [ ] Have ERD, API examples, [manual](user-manual.md), test report and a
  device-independent explanation available offline. If network or audio fails,
  explain the limitation and show the previously recorded evidence with its
  date and environment; do not represent it as a live success.
- [ ] Obtain instructor decisions on the PLUS and third-party radio streams;
  verify accessibility and the language requirements before final presentation.

## Possible questions for the defense

1. Why does the identity use a record groove, a tonearm and a night palette?
2. How do navigation, loading/error states and alternatives to gestures help
   accessibility? Which device checks remain pending?
3. What is the difference between ON AIR and YOUR FREQUENCY, and which signals
   affect ranking? How do two users receive different results?
4. Where are authentication, authorization and validation implemented on the
   demonstrated commit? Which middleware work is still on a separate branch?
5. How do the transaction, unique index and composite foreign keys prevent a
   duplicate or inconsistent seat booking?
6. Which data come from TMDB, which are simulated, and how are third-party
   stations attributed? What happens if the network fails?
7. What did each member actually contribute, where is the commit or review, and
   what can they explain or change? What evidence has not yet been collected?
