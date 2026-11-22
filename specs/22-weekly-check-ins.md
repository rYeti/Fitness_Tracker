# Weekly check-ins — spec

Prefix `CHECK` · Status: as-built 2026-11-22 · Code: API `Controllers/CheckInController.cs`, check-in actions on `TrainerConsoleController`, `Services/{CheckInService,CheckInWeekCalculator}.cs`, `CheckIns/{CheckInWeeks,CheckInQuestions}.cs`, `Models/{WeeklyCheckIn,TrainerCheckInForm}.cs`; app `lib/feature/check_in/`, console `check_ins_screen.dart`, `check_in_card.dart`, `check_in_settings_sheet.dart`, `check_in_questions_*`, `check_ins_provider.dart`

## 1. Purpose
Once a week the client answers a few questions; the check-in arrives already filled with the
week's sessions, average calories, days on target and weight trend, and the trainer reviews it.

## 2. Scope
In: schedule (day, macro), questions (client / trainer standard / built-in), the week's figures,
submit, inbox, review, reminders, the client's due card.
Out: the figures' source rules (`REVIEW`, `TNUT`).

## 3. Domain model
- On `TrainerClient`: `CheckInDay` (ISO 1 = Mon … 7 = Sun; null = not scheduled),
  `CheckInMacro` (protein|carbs|fat), `CheckInQuestionsJson` (client's own set).
- `TrainerCheckInForm` `(TrainerId, QuestionsJson)`: the trainer's standard set.
- **WeeklyCheckIn** `(TrainerId, ClientId, WeekEnding: DateOnly, AnswersJson, Energy?, Sleep?,
  Note? (older rows), StatsJson (frozen figures), SubmittedAt, ReviewedAt?)`.
- Questions: 1–10, text ≤200 chars; built-ins stored by key.

## 4. Requirements
- CHECK-R1 Check-ins SHALL be online-only: not a chat message, not a synced root.
- CHECK-R2 A week SHALL be the seven days ending on the check-in day, as a `DateOnly`; ISO
  weekday SHALL be converted to `DayOfWeek` in exactly one place.
- CHECK-R3 WHILE `CheckInDay` is null, `GET api/CheckIn/current` SHALL answer "not scheduled".
- CHECK-R4 A client SHALL be asked their own set, else the trainer's standard set, else the
  built-in three (energy 1–5, sleep 1–5, note) — `CheckInQuestions.Resolve`.
- CHECK-R5 A built-in SHALL be stored as its key, so it is worded in the reader's language.
- CHECK-R6 The server SHALL mint every question id and keep it only while kind and wording are
  unchanged; answers to other ids SHALL be 409 `questions_changed`.
- CHECK-R7 Answers SHALL be frozen beside the question as asked (`AnswersJson`); older rows read
  back from `Energy`/`Sleep`/`Note`; a shipped phone's `{energy, sleep, note}` SHALL be stored as
  the built-in three.
- CHECK-R8 The figures SHALL be computed when the client submits and frozen into `StatsJson`;
  they SHALL reuse the nutrition pane's per-day fold and the attendance chart's session count.
- CHECK-R9 A macro with no target SHALL be null ("No target"), never 0 days.
- CHECK-R10 Weight trend SHALL compare this week's average weigh-in with last week's; weigh-in
  dates SHALL NOT go through `ClientDayWindow`.
- CHECK-R11 The inbox SHALL be the console shell's (its count is the nav badge) and list a client
  at their oldest unreviewed answer; Client Detail SHALL show the check-in card first.
- CHECK-R12 Reminders SHALL be one-off notifications at absolute instants, never a weekly repeat.
- CHECK-R13 Questions SHALL have their own endpoints (a shipped console's `check-in-settings`
  body doesn't carry them).
- CHECK-R14 Trainer writes (settings, questions, reviewed) SHALL carry
  `RequireEntitledLicenceFilter`.

## 5. Invariants
- CHECK-I1 Sunday is 0 in `DayOfWeek` and 7 in ISO (`docs/trainer-weekly-check-in.md`).
- CHECK-I2 `tz.local` is UTC in this app, so a weekly repeat fires at the wrong hour.

## 6. Interfaces
`GET api/CheckIn/current`, `POST api/CheckIn`; `api/TrainerConsole`: `GET check-ins` (inbox),
`GET {clientId}/check-in`, `PUT {clientId}/check-in-settings`, `GET/PUT check-in-questions`,
`PUT {clientId}/check-in-questions`, `POST {clientId}/check-ins/{weekEnding}/reviewed`.
App: `CheckInScreen`, `CheckInDueCard`, `CheckInProvider`; console `CheckInsScreen`,
`CheckInCard`, `CheckInSettingsSheet`, `CheckInQuestionsEditor`.

## 7. Non-functional
Wording checked at 360 px in DE and EN.

## 8. Acceptance criteria
- Given check-in day Sunday (7), the week ends on Sunday and starts Monday (CHECK-R2).
- Given the trainer rewords a question after the client opened the form, submit is 409
  `questions_changed` (CHECK-R6).
- Given no protein target, the protein figure reads "No target" (CHECK-R9).
- Given a client edits last week's meals after submitting, the submitted figures don't change
  (CHECK-R8).

## 9. Open questions
- Q-CHECK-1 Can a client submit late (after the week's day passes), and for how long? The spec
  should state the window.

## 10. Sources
`docs/trainer-weekly-check-in.md` (incl. §14).
