# Progress & dashboard — spec

Prefix `PROG` · Status: as-built 2026-11-22 · Code: app `lib/feature/dashboard/`, `lib/feature/progress/` (`domain/chart_scale.dart`, `domain/progress_ranges.dart`, `presentation/view/progress_dashboard_view.dart`), `lib/core/widgets/personal_best_card.dart`

## 1. Purpose
The trainee's home screen (today at a glance) and the Progress tab (gym and nutrition trends over
a chosen range).

## 2. Scope
In: Dashboard (greeting, today's workout or rest day, check-in due card, weight card, today's
intake), Progress (gym tab: frequency, per-exercise graphs and PBs; nutrition tab: summary
stats, calorie trend vs goal, adaptive TDEE card, weight–calorie correlation, weekly averages),
time ranges. Out: the data's own rules (feature specs).

## 3. Domain model
- `TimeRange`: week, month, threeMonths, allTime, custom.
- `ChartScale`: the scale one axis was drawn with.

## 4. Requirements
- PROG-R1 A range of N days SHALL span exactly N days ending today (week 7, month 30, three
  months 90).
- PROG-R2 WHERE the user lacks Pro, all-time and custom ranges SHALL be capped at the last 90
  days, and the PBs, exercise graphs, correlation chart and adaptive TDEE SHALL be locked with a
  visible way to the paywall.
- PROG-R3 Anything that prints a chart value (tooltip, axis label) SHALL read the source record
  or its `ChartScale`, never `spot.y`.
- PROG-R4 Two axes SHALL get one `ChartScale` each over the same tick count, series plotted in
  tick units.
- PROG-R5 fl_chart's default tooltip, bottom-axis interval and curve SHALL each be replaced.
- PROG-R6 Each day's calorie goal on the trend SHALL come from `targetFor` for that day
  (`GOAL-R1`).
- PROG-R7 The dashboard's workout card and "Rest day" SHALL come from one
  `trainingSessionIdsOn` read (`GOAL-R6`).
- PROG-R8 The check-in due card SHALL show when a check-in is open (`CHECK`).
- PROG-R9 A chart with one label per column SHALL be laid out for a phone (labels never wrap one
  bar at a time).
- PROG-R10 Every card SHALL have loading, empty and error states (`UI-R10`).

## 5. Invariants
- PROG-I1 Charts printed `0.3333333333333333` and `99 kcal` from rescaled `spot.y`
  (`docs/progress-charts.md`).

## 6. Interfaces
`DashboardScreen`, `GreetingCard`, `DashboardWeightCard`, `CheckInDueCard`, `ProgressScreen`
(`progress_dashboard_view.dart`), `PersonalBestCard`.

## 7. Non-functional
Reads only from the device database (offline).

## 8. Acceptance criteria
- Given "last 7 days", the average is over 7 days (PROG-R1).
- Given a free user selecting all-time, the chart starts 89 days ago (PROG-R2).
- Given a dual-axis chart, the tooltip shows the real kcal and kg (PROG-R3).

## 9. Open questions
- Q-PROG-1 `docs/codebase-architecture-review-2026-10.md` mentions a loose
  `feature/progress_dashboard_view.dart`; it now sits under `feature/progress/`. Is the
  Progress tab meant to stay one ~1 600-line view, or be split by tab?

## 10. Sources
`docs/progress-charts.md`, `docs/workout-personal-best.md` §7,
`docs/trainer-console-attendance-chart.md` (the label rule), `docs/trainee-screens-audit-2026-10.md`.
