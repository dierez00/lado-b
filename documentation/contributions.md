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

Inspected locally after fetching on 2026-12-10; PRs, hosted review state and
current hosted CI were not independently inspected. A branch or authored
commit is not proof of a merged PR or review.

| Identity as recorded by Git | Ref / example commits | Observed scope | Review / PR |
| --- | --- | --- | --- |
| `dierez00` | `origin/main`, `d6c102f`, `bfcc083`, `5975402` | CI seeding, catalog fix, radio tuner | Historical CI run in [checklist](release-checklist.md); PR/review pending verification |
| `crisvargas25` | `origin/feat/backend-hardening`, `44d9226`, `e65745b`, `0d64798` | Auth middleware, dependencies and catalog changes on that branch | Not on baseline main; PR/review pending verification |
| `DanielVg676` | `origin/feat/hybrid-search-ui`, `b0a5c33`, `11eb815` | Hybrid search UI and import-error coverage on that branch | Not on baseline main; PR/review pending verification |
| `NataliaNiebla` | `docs/natalia-design-documentation` | Local documentation work; record actual commits below after creation | Local only; publication, PR, review and CI pending |

No earlier commit by Natalia was found in the fetched refs. This does not rule
out contributions in Figma, local work or other systems; add those only with
verifiable links or confirmation and credit the actual author.

## D contribution ledger

| Scope / requirements | Files / evidence | Branch / commits | PR, review and CI |
| --- | --- | --- | --- |
| Identity and prototype inventory · 1, 20 | [identity](identity.md), [screen inventory](screen-inventory.md); Figma coverage pending inspection | `docs/natalia-design-documentation`; commit: see Git history | Not published; pending |
| Database and manual · 20 | [ERD](erd.md), [user manual](user-manual.md); source migrations and UI | Same branch; commit: see Git history | Not published; pending |
| Traceability and delivery · 1, 19, 20 | [traceability](traceability.md), this ledger, [demo script](demo-script.md) | Same branch; commit: see Git history | Not published; pending |

Before submission add actual PR URLs, reviewers, CI run URLs and the precise
contribution of each member after they exist. Do not put credentials or private
URLs in this file. One reviewer must be a different team member, and required
CI must pass before merge according to the team's working agreement.
