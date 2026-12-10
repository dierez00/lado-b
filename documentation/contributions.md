# Individual contributions and review record

This record separates observed Git evidence from assignments and future work.
It is not a substitute for each student's technical defense. The official
brief requires identifiable commits and an individual defense (section 8), and
individual history among the final submission items (section 12).

## Confirmed assignment

The current team plan assigns four work areas; Natalia Niebla Rosales is
member D, responsible for design, documentation and demo. Names for A, B and C
and the mapping between Git identities and legal names require team
confirmation. A separate earlier five-role proposal differs; do not silently
substitute it for the confirmed assignment.

| Member | Responsibility in current team plan | Name / mapping |
| --- | --- | --- |
| A | Mobile QA, device regression and screenshot evidence | Pending team confirmation |
| B | Backend, middleware, catalog and test hardening | Pending team confirmation |
| C | Flutter experience, hybrid-search UI and radio UX | Pending team confirmation |
| D | Design, documentation and demo | Natalia Niebla Rosales |

## Observable Git evidence at this baseline

The other members’ refs below were inspected locally after fetching on
2026-12-10; their PR and review states remain unverified. Natalia’s publication
and draft PR were observed on GitHub. A branch or authored commit is not proof
of a merged PR or review.

| Identity as recorded by Git | Ref / example commits | Observed scope | Review / PR |
| --- | --- | --- | --- |
| `dierez00` | `origin/main`, `d6c102f`, `bfcc083`, `5975402` | CI seeding, catalog fix, radio tuner | Historical CI run in [checklist](release-checklist.md); PR/review pending verification |
| `crisvargas25` | `origin/feat/backend-hardening`, `44d9226`, `e65745b`, `0d64798` | Auth middleware, dependencies and catalog changes on that branch | Not on baseline main; PR/review pending verification |
| `DanielVg676` | `origin/feat/hybrid-search-ui`, `b0a5c33`, `11eb815` | Hybrid search UI and import-error coverage on that branch | Not on baseline main; PR/review pending verification |
| `NataliaNiebla` | `docs/natalia-design-documentation`: `0a43f8e`, `913f303`, `90a3a8b`, `9299ec4`, `febacd7`, `5c6cacf`, `f1021dd` | Published identity, screen inventory, ERD, manual, traceability, contributions and demo documentation | [PR #3](https://github.com/dierez00/lado-b/pull/3), draft; teammate review pending |

No earlier commit by Natalia was found in the fetched refs. This does not rule
out contributions in Figma, local work or other systems; add those only with
verifiable links or confirmation and credit the actual author.

## D contribution ledger

| Scope / requirements | Files / evidence | Branch / commits | PR, review and CI |
| --- | --- | --- | --- |
| Identity and prototype inventory · 1, 20 | [identity](identity.md), [screen inventory](screen-inventory.md); Figma coverage pending inspection | `docs/natalia-design-documentation`; commit: see Git history | [PR #3](https://github.com/dierez00/lado-b/pull/3), draft; review pending |
| Database and manual · 20 | [ERD](erd.md), [user manual](user-manual.md); source migrations and UI | Same branch; commit: see Git history | [PR #3](https://github.com/dierez00/lado-b/pull/3), draft; review pending |
| Traceability and delivery · 1, 19, 20 | [traceability](traceability.md), this ledger, [demo script](demo-script.md) | Same branch; commit: see Git history | [PR #3](https://github.com/dierez00/lado-b/pull/3), draft; review pending |

## Publication and validation evidence

Natalia published the seven commits listed above under Git identity
`NataliaNiebla` on `docs/natalia-design-documentation`. [Pull Request #3](https://github.com/dierez00/lado-b/pull/3)
targets `main` and is a **draft**, pending a different team member's review.
When the PR was created, GitHub reported no conflicts and 2/2 successful CI
checks. That CI observation applies to the then-current head `f1021dd`; check
the PR again after later commits. Publication is not a merge or a review.

On a temporary source snapshot, backend checks used Node 22.22.3 and an isolated
MySQL 8.4.13 test database: typecheck and build passed, as did 33/33 tests.
The first test run passed 32/33: a Windows-generated archive had changed a
shell script to CRLF. Normalizing that script to LF only in the temporary
snapshot yielded the successful full rerun; the repository was not changed.

With Flutter 3.50.1, dependency resolution, formatting and analysis passed;
51/51 Flutter tests passed. The test output included an SVG warning about an
unhandled `<style/>` element. These checks do not replace device regression.
`git diff --check` passed, and a scan for common secret patterns found no
matches. No production database was used.

## Remaining evidence

- Record the actual reviewer and review outcome, and confirm CI on the final
  PR head before merge. Team rules require a different team member's review.
- Confirm the contributions, PRs and review evidence for the other members;
  their branch commits are not proof of completed collaboration or merges.
- Complete final Figma visual and navigation review, device comparison and
  real screenshots, current release device regression, and instructor approval
  of YOUR FREQUENCY as PLUS. Requirement 19 remains open until the required
  collaboration and review evidence exists.
