# ForgeForm module specs

One spec per module, written for **spec-driven development**: the spec is changed first,
the code second, and a test names the requirement it proves.

These specs were written on 2026-11-22 from the code on `main` (`96d39fb`, API schema at
drift version 51) and from the documents in `docs/`. They describe **what the system does
today** ("as-built"), so the first change made against any of them starts from the truth.
Where code and docs disagree, or the owner hasn't decided something, the spec says so
under *Open questions*; every open question is also collected in
[`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md).

## How to use them

1. **Before a change**, find the module below and read its spec, then the `docs/` files
   it lists under *Sources* (those hold the reasoning; the spec holds the rules).
2. **Write the change into the spec first**: add or edit requirements, give new ones the
   next free ID, mark a removed one `~~XXX-R7~~ (removed YYYY-MM-DD: why)` rather than
   renumbering. IDs are permanent, because tests and PRs cite them.
3. **Implement**, then **test** the requirement through the public surface
   (`docs/testing-guidelines.md`: one rule, one place, by behaviour, never by call count).
   Put the ID in the test name or a comment, e.g. `// FOOD-R4`.
4. **In the PR**, list the IDs added, changed or removed.
5. A new module gets a new file from the template at the end of this page and a row in the
   index.

A spec states rules; it does not explain them. The "why" lives in `docs/` and stays there
(CLAUDE.md's "explain the implementation" document is still owed for every planning
phase). When a spec rule and a `docs/` rule conflict, **raise it**, don't pick one.

## Requirement language

Requirements use EARS phrasing so each one is testable:

| Pattern | Form |
|---|---|
| Ubiquitous | The system SHALL … |
| Event | WHEN *trigger*, the system SHALL … |
| State | WHILE *state*, the system SHALL … |
| Unwanted | IF *condition*, THEN the system SHALL … |
| Optional | WHERE *feature/platform*, the system SHALL … |

**SHALL** is binding; **SHOULD** is the intended default that may be broken with a reason
written in the PR. *Invariants* are SHALL rules whose breaking has already cost a bug; each
cites the doc that recorded it.

"Client" in a requirement means the trainee (a person), never the app. "The app" is the
Flutter client; "the API" is ASP.NET Core; "the console" is the Trainer Console surface of
the app. Domain words follow `GLOSSARY.md` (programme vs plan, Free choice vs Cycle,
Extend, Running out).

## Index

### Platform

| # | Spec | Prefix | Covers |
|---|---|---|---|
| 01 | [API platform](01-api-platform.md) | `PLAT` | Error shape, rate and size limits, headers, CORS, forwarded headers, caller id, client-minted ids, change stamping |
| 02 | [Auth & accounts](02-auth-and-accounts.md) | `AUTH` | Register, login, tokens, reset, email confirmation and change, deletion |
| 03 | [Legal & privacy](03-legal-and-privacy.md) | `LEGAL` | Consent, minimum age, §312k cancellation, legal links, export, retention |
| 04 | [Client networking](04-client-networking.md) | `NET` | `ApiClient`, refresh, session-ended latch, pinning, shared adapter |
| 05 | [Device database](05-device-database.md) | `DB` | Drift schema, SQLCipher, sync triggers, migrations |
| 06 | [Sync](06-sync.md) | `SYNC` | Push, pull feed, tombstones, lease, scheduler, foreground pull |
| 07 | [Push & notifications](07-push-and-notifications.md) | `PUSH` | FCM tokens, data-only pushes, local reminders |
| 08 | [Premium & paywall](08-premium-and-paywall.md) | `PREM` | RevenueCat, web billing, `PremiumGate`, free limits |
| 09 | [Trainer licensing](09-trainer-licensing.md) | `LIC` | Tiers, seats, Stripe, grace, read-only |
| 10 | [App shell & onboarding](10-app-shell-and-onboarding.md) | `SHELL` | Routing, `PostAuthHome`, gates, trainee tabs, settings, locale/theme |
| 11 | [Design system & UI rules](11-design-system.md) | `UI` | Tokens, shared widgets, states, a11y, formatting, l10n |

### Trainee app

| # | Spec | Prefix | Covers |
|---|---|---|---|
| 12 | [Food tracking](12-food-tracking.md) | `FOOD` | Diary, foods, barcode, portions, meal templates, micronutrients |
| 13 | [Nutrition goals](13-nutrition-goals.md) | `GOAL` | `UserSettings`, calorie/macro goals, trainer targets on the device, adaptive TDEE |
| 14 | [Gym tracking](14-gym-tracking.md) | `GYM` | Exercises, workouts, plans and schedules, active workout, PBs, import |
| 15 | [Weight tracking](15-weight-tracking.md) | `WEIGHT` | Weigh-ins, weight goal |
| 16 | [Body measurements](16-body-measurements.md) | `MEAS` | Six measures, premium entry, console read |
| 17 | [Progress photos](17-progress-photos.md) | `PHOTO` | Online-only photos, storage prefix |
| 18 | [Progress & dashboard](18-progress-and-dashboard.md) | `PROG` | Home dashboard, Progress charts |

### Shared between trainee and trainer

| # | Spec | Prefix | Covers |
|---|---|---|---|
| 19 | [Chat](19-chat.md) | `CHAT` | E2E encryption, keys and pinning, hub, outbox, attachments |
| 20 | [Avatars](20-avatars.md) | `AVATAR` | Profile pictures |
| 21 | [Trainer–client relationship](21-trainer-client-relationship.md) | `REL` | Invites, join links, seats at redemption, ending a relationship |
| 22 | [Weekly check-ins](22-weekly-check-ins.md) | `CHECK` | Pre-filled check-in, questions, inbox, reminders |
| 23 | [Exercise demo videos](23-exercise-demo-videos.md) | `DEMO` | Trainer's own videos, client playback |

### Trainer Console

| # | Spec | Prefix | Covers |
|---|---|---|---|
| 24 | [Console shell, roster & live updates](24-console-shell-and-roster.md) | `CON` | Gate, shell, active client, roster, KPIs, `ClientDataChanged` |
| 25 | [Client detail & session review](25-client-detail-and-session-review.md) | `REVIEW` | Client Detail panes, attendance, session history |
| 26 | [Workout builder & programmes](26-workout-builder-and-programmes.md) | `BUILD` | Client workouts/plans, programme library, assign, schedules, Extend |
| 27 | [Trainer nutrition](27-trainer-nutrition.md) | `TNUT` | Targets, meal library, nutrient pins, Nutrition pane |

### Delivery

| # | Spec | Prefix | Covers |
|---|---|---|---|
| 28 | [Web delivery, website & releases](28-delivery-and-releases.md) | `OPS` | Web bundle, CSP, nginx/Dokploy, Cloud Run, Android release, website |

## Template

```markdown
# <Module> — spec

Prefix `XXX` · Status: as-built YYYY-MM-DD · Code: <main folders>

## 1. Purpose
One paragraph: what the module is for and who uses it.

## 2. Scope
In: … Out: … (and which spec owns it)

## 3. Domain model
Entities, the fields that carry rules, which side owns each field.

## 4. Requirements
XXX-R1 … (EARS, one testable rule each)

## 5. Invariants
XXX-I1 … (rules a past bug paid for; cite the doc)

## 6. Interfaces
API routes, hub methods, client entry points.

## 7. Non-functional
Security, offline, performance, a11y, i18n — only what's specific to this module.

## 8. Acceptance criteria
Given / When / Then, each naming the requirement IDs it proves.

## 9. Open questions
Q-XXX-1 …

## 10. Sources
docs and code to read.
```
