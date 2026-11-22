# Weight tracking — spec

Prefix `WEIGHT` · Status: as-built 2026-11-22 · Code: app `lib/feature/weight_tracking/`, `lib/core/database/daos/weight_record_dao.dart`, `lib/core/sync/body_sync.dart`, `lib/feature/dashboard/widgets/dashboard_weight_card.dart`; API `Controllers/WeightTrackingController.cs`, `Services/WeightTrackingService.cs`, `Models/WeigthTracking.cs`

## 1. Purpose
A trainee records their body weight over time, sets a starting and goal weight, and sees their
trend and progress; their trainer sees the history.

## 2. Scope
In: weigh-ins, the weight goal screen, the weight chart and progress card, the dashboard weight
card. Out: the console's weight read (`REVIEW`), adaptive TDEE (`GOAL`).

## 3. Domain model
- **WeightTracking** (synced root) `(Id, UserId, Date, Weight kg, Note?)`. `Date` is a
  wall-clock time, not a day marker.
- `StartingWeight?`, `GoalWeight?` on `UserSettings` (nullable since schema 51).

## 4. Requirements
- WEIGHT-R1 A weigh-in SHALL be 1–1000 kg with a note ≤1000 chars; out-of-range input SHALL be
  refused on screen.
- WEIGHT-R2 Weight SHALL be shown with `DisplayFormat.compact`/`kg` and edited with
  `DisplayFormat.field`/`fieldHint`, never `toString()`; a decimal comma SHALL be accepted.
- WEIGHT-R3 Starting and goal weight SHALL be null until the user supplies them; the pull SHALL
  write a null it is sent.
- WEIGHT-R4 Progress toward the goal SHALL be shown only when starting, current and goal weight
  all exist.
- WEIGHT-R5 Profile setup SHALL queue the starting weigh-in for sync (`SHELL-R7`).
- WEIGHT-R6 A weigh-in's date SHALL NOT be read through `ClientDayWindow` (it is not a day
  marker).
- WEIGHT-R7 Rows in the weight log holding 44 px buttons SHALL set standard density.
- WEIGHT-R8 Weight history SHALL be exportable as CSV for free (`exportWeightCsv`).

## 5. Invariants
- WEIGHT-I1 A plausible default (70 kg) showed a new user 21.6 kg lost after one weigh-in
  (`docs/weight-goal-defaults.md`).

## 6. Interfaces
`POST/GET api/WeightTracking/TrackWeight`, `PUT/DELETE api/WeightTracking/TrackWeight/{id}`;
`WeightTrackingScreen`, `WeightGoalScreen`, `WeightChart`, `WeightProgressCard`,
`WeightProvider`, `WeightRepository`.

## 7. Non-functional
Offline-first like every synced root.

## 8. Acceptance criteria
- Given a new user with one weigh-in and no goal, no "lost" figure is shown (WEIGHT-R3, R4).
- Given "82,4" typed, 82.4 kg is stored (WEIGHT-R2).

## 9. Open questions
- Q-WEIGHT-1 Units: everything is kg. Is lb support wanted (the set table has a `WeightUnit`,
  weigh-ins don't)?

## 10. Sources
`docs/weight-goal-defaults.md`, `docs/test-phone-findings-2026-10.md`,
`docs/trainer-weekly-check-in.md` (weigh-in dates).
