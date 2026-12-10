# LADO B identity

![LADO B record-groove mark](lado-b-mark.svg)

**Every story has another side.** The mark pairs a record groove with the line
of a tonearm. Its colors are drawn from the application palette. It is original
to this project and does not use archival art or a third-party soundtrack.

LADO B connects cinema, music and discovery: its B-side concept evokes the
other side of a record and the stories behind films. Night-time radio controls,
deep violet surfaces and magenta light inform the visual direction. María
Grever is a conceptual inspiration, not an endorsement or representation.
The application name remains Spanish; the implemented interface is in English.

The [LADO B Mobile UI Concept in Figma](https://www.figma.com/design/0j9LDEyLqJQqYUAyIe7Gcy)
is the design reference. Natalia reports that the five original concept screens
(HOME, MOVIES, ON AIR, YOUR FREQUENCY and MOVIE DETAILS) were preserved and the
file was expanded with 24 additional editable screens, four reusable components and 79
navigation connections. The design uses the Flutter palette below and Barlow
Condensed and Source Sans 3. These counts are reported from the Figma work;
they have not been independently checked in this documentation update.

The Figma frames are prototypes, not screenshots of the running application
or proof that a flow works on a device. Final visual review, manual navigation
checks and comparison with the product on a device remain pending. Compare
coverage against the [implemented screen inventory](screen-inventory.md);
do not mark requirement 1 complete solely from the expansion of the file.

| Token | Color | Role |
| --- | --- | --- |
| Background | `#140E1D` | App canvas and text on pink |
| Surface | `#241B33` | Cards and navigation |
| Text | `#F7EFF8` | Primary content |
| Muted | `#C8BCD5` | Supporting copy |
| Accent | `#EF83AD` | Actions and selected frequency mark |
| Station | `#AD8AD0` | Secondary instrumentation |

Barlow Condensed carries the display style; Source Sans 3 serves copy and
controls. The bundled [Barlow Condensed license](../frontend/assets/fonts/OFL-Barlow.txt)
and [Source Sans 3 license](../frontend/assets/fonts/OFL-SourceSans3.txt) are
also available in-app. Both fonts came from the
[pinned Google Fonts source](https://github.com/google/fonts/tree/5026800714d07231937d92eb4cceabf06e05d74e/ofl).

The ON AIR tuner is interactive: drag and release the needle to snap to a
station, tap a marker, use previous/next controls or swipe the station panel.
The selected frequency and the available station controls provide alternatives
to dragging; station switching retunes an active stream.

## Interaction and accessibility decisions

- The five destinations are Home, Movies, ON AIR, For You and Profile. The
  shell uses a navigation bar on narrow layouts and a navigation rail on wider
  layouts. The app bar exposes notifications and Credits.
- Cards, labeled controls and concise status messages support scanning. Where
  implemented, loading indicators, empty states and retry actions make network
  failures visible. Check each screen in the inventory rather than assuming all
  states have equal coverage.
- ON AIR combines an adjustable FM-style tuner, station selection, live stream,
  attribution and a shared mini player. Its controls have semantic labels;
  a seat list is also available as an alternative to the seat map.
- YOUR FREQUENCY is the personalized recommendations experience in For You;
  it uses preference, favorite and review signals and can filter by station.
  ON AIR is the radio experience, not the recommendation algorithm. Instructor
  approval of YOUR FREQUENCY as the exclusive PLUS remains pending.
- Verify on devices with large text, assistive technology and network failures;
  existing tests and historical runs do not prove every combination.

## Figma coverage to review

The official brief calls for welcome/login and registration, home and now
showing, catalog/search, film detail, upcoming, events, cinemas/showtimes,
seat selection/confirmation, favorites/reviews, profile, admin and PLUS.
Also compare ON AIR, station recommendations, notifications and Credits. For
each, review guest/member/admin access, loading, empty, error, success and
responsive states where applicable. Map individual frames and connections to
these targets during final review; the reported totals alone do not establish
that every target or state is covered.
