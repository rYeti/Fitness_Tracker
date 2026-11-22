# Client detail & session review — spec

Prefix `REVIEW` · Status: as-built 2026-11-22 · Code: API `Services/TrainerClientProgressService.cs`, `ClientTrainingFolds.cs`, `ClientDayWindow`, progress actions on `TrainerConsoleController`; app console `view/{client_detail_screen,session_review_screen}.dart`, `providers/{client_detail_provider,session_review_provider}.dart`

## 1. Purpose
Let a trainer see one client's real training and body data: what they did, against what was
planned, and how they're trending.

## 2. Scope
In: Client Detail (check-in card, weight, measurements, photos, attendance by week, strength
progression, current plan and run-out), Session Review (session history with sets, weight, reps,
RPE, set type, side, notes). Out: nutrition pane (`TNUT`), editing plans (`BUILD`).

## 3. Domain model
- Attendance: 12 weeks of `(WeekStart, PlannedSessions, CompletedSessions)`.
- Strength progression: `(ExerciseId, ExerciseName, CurrentWeight, DeltaFromPrevious)`.
- Session summary: sessions with exercises, prescribed sets and logged sets.
- A **day** a client logged against is their local midnight stored as UTC.

## 4. Requirements
- REVIEW-R1 Every read SHALL first check the caller is the client's Active trainer (else 404/403
  per endpoint).
- REVIEW-R2 Every day SHALL be read through `ClientDayWindow` (`DayOf` for a day, `StartOf` for a
  bound); the server SHALL hand the console a day as UTC midnight; the console SHALL never call
  `toLocal()` on it.
- REVIEW-R3 Sessions SHALL be counted and shown only for the current programme
  (`FilterToCurrentProgramme`, the single definition of the predicate).
- REVIEW-R4 Retired exercises SHALL be shown only where they were logged; prescriptions SHALL be
  read as they were at the session, never as the present.
- REVIEW-R5 A session SHALL be completed, skipped or neither; completed wins.
- REVIEW-R6 Session history SHALL be bounded (`count`, reading `count * 2` rows to fold duplicate
  pushes by their idempotency key).
- REVIEW-R7 Weight history SHALL cover the last 365 days.
- REVIEW-R8 Measurements SHALL follow `MEAS-R4` (client's entitlement; `locked` with no values).
- REVIEW-R9 Photos SHALL follow `PHOTO-R7`/`PHOTO-R10`.
- REVIEW-R10 RPE, set type and side SHALL be shown as logged; a field the client didn't send is
  "—", not 0.
- REVIEW-R11 A client's exercise note SHALL appear in Session Review.
- REVIEW-R12 The attendance chart SHALL lay out 12 week labels on a phone without wrapping.
- REVIEW-R13 A de-duplication fold SHALL use the write path's own idempotency key.

## 5. Invariants
- REVIEW-I1 Reading history tables as the present broke Session Review three ways
  (`docs/trainer-session-review.md`).
- REVIEW-I2 A session showed on the day before the client trained, for anyone east of UTC
  (`docs/trainer-console-session-dates.md`).
- REVIEW-I3 An idempotent outer call doesn't make its side effects idempotent
  (`docs/trainer-console-duplicate-rows.md`).

## 6. Interfaces
`api/TrainerConsole/{clientId}/`: `weight-history`, `measurements`, `photos`, `workout-summary`,
`workout-history`, `session-history?count=`, `check-in`. `ClientDetailScreen`,
`SessionReviewScreen`, `ClientDetailProvider`, `SessionReviewProvider`.

## 7. Non-functional
- One query per section (no N+1); `AsNoTracking` only where nothing is written back
  (`docs/trainer-console-loading.md`).

## 8. Acceptance criteria
- Given a client in Berlin trains Tuesday 08:00, the session shows on Tuesday (REVIEW-R2).
- Given the client left plan A for plan B, plan A's sessions are not counted (REVIEW-R3).
- Given the same session pushed twice, it is shown once (REVIEW-R6, REVIEW-R13).

## 9. Open questions
None.

## 10. Sources
`docs/trainer-session-review.md`, `docs/trainer-console-session-dates.md`,
`docs/trainer-console-duplicate-rows.md`, `docs/trainer-console-loading.md`,
`docs/trainer-console-attendance-chart.md`, `docs/logged-set-sync.md`,
`docs/trainer-exercise-notes.md`.
