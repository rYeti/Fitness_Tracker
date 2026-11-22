# Console shell, roster & live updates — spec

Prefix `CON` · Status: as-built 2026-11-22 · Code: app `lib/feature/trainer_console/presentation/` (`view/trainer_console_gate.dart`, `trainer_console_home.dart`, `trainer_dashboard_screen.dart`, `widgets/trainer_console_shell.dart`, `client_switcher.dart`, `providers/{active_client_provider,trainer_console_provider,console_live_updates}.dart`, `widgets/refresh_failed_notice.dart`), `lib/core/utils/pane_reads.dart`; API `Services/TrainerRosterService.cs`, `LiveUpdate{Notifier,Dispatcher,Middleware}.cs`, `Hubs/ChatHub.JoinTrainerGroup`

## 1. Purpose
The trainer's workspace: a shell with seven sections, one active client shared by every pane,
a roster with KPIs, and live refresh when a client logs something.

## 2. Scope
In: the gate, the shell and its navigation, the active-client selection, the Dashboard (KPIs and
roster grid/table), live updates and refetch rules, shared pane-read rules.
Out: each pane's content (`REVIEW`, `BUILD`, `TNUT`, `CHECK`, `CHAT`), licence UI (`LIC`).

## 3. Domain model
- Sections (`TrainerConsoleRoute`): dashboard, messages, builder, programmes, nutrition,
  sessionReview, checkIns.
- `ActiveClientProvider`: the single active client, created in `trainer_console_home.dart`.
- KPIs `(ActiveClientCount, AvgAdherencePercent, SessionsThisWeek, AlertCount)`; roster entry
  `(ClientId, ClientName, ProgramLabel?, PlanEndsOn?, AdherencePercent?, LastSessionDate?)`.
- `ClientDataChanged {clientId, areas}` on the trainer group `trainer:{trainerId}`.

## 4. Requirements

**Shell**
- CON-R1 The console SHALL be reached only through `TrainerConsoleGate` (`isTrainer`); the gate
  is UX, not security (`REL-R10`).
- CON-R2 WHERE desktop (>1024), sections SHALL be a sidebar; WHERE mobile, bottom tabs with a
  "More" sheet; labels and semantics come from one `TrainerConsoleRoute` extension.
- CON-R3 Badges (unread chat, check-ins to review) SHALL be part of the nav item's semantic label.
- CON-R4 "My training" SHALL leave the console without signing out (`SHELL-R4`).
- CON-R5 Sections SHALL be built lazily (`LazyIndexedStack`): `IndexedStack` builds every child.

**Active client**
- CON-R6 There SHALL be exactly one active-client selection, at the shell; no pane keeps its own.
- CON-R7 Switching client SHALL re-derive every visible pane without a navigation reload; a write
  answer SHALL be applied only to the visit it was made in (client generation, not client id); a
  switch SHALL clear the last client's busy flags and errors.

**Roster and KPIs**
- CON-R8 A trainer-facing aggregate SHALL read a bounded window and return one row per client;
  roster adherence is over the last 28 days, KPIs over the current week (Monday start).
- CON-R9 The roster SHALL offer grid and table; WHERE mobile, the table SHALL be a usable layout
  (the toggle must visibly change the view).
- CON-R10 A roster card SHALL show a plan-running-out badge for a trainer's Cycle
  (`planRunOut`, `BUILD-R18`).
- CON-R11 Over the seat limit the dashboard SHALL say nobody is removed (`LIC-R6`).

**Live updates**
- CON-R12 `ClientDataChanged` SHALL travel on the existing `ChatHub` socket, never a second hub.
- CON-R13 The console SHALL call `JoinTrainerGroup()` after every connect and reconnect; a failed
  join throws `HubException` and is retried with backoff; the hub remembers a found licence per
  instance for an hour, never a no.
- CON-R14 A trainer-group join SHALL be followed by a refetch (`trainerGroupJoined`), the first
  included, plus one when a reconnect's first join fails (`trainerGroupJoinFailed`); never on
  connection status.
- CON-R15 The event SHALL be sent only to trainers Active with the client, only after the change
  commits, and carry no data; the notifier's only query is for the owners' Active trainers.
- CON-R16 The console SHALL refetch through its own endpoints: a pane ~1 s after a burst (ceiling
  5 s), roster and KPIs ~3 s (ceiling 15 s); a pane nobody sees catches up when shown
  (`LiveRefreshPane`).
- CON-R17 The console SHALL also refetch on focus and reconnect; focus and joins share one 30 s
  cooldown (deferred, never dropped). A missed event costs freshness, never correctness.
- CON-R18 The connection SHALL be started afresh when SignalR's reconnect gives up.
- CON-R19 A roster change (join, remove) SHALL be told by `RosterChangedAsync` (`REL-R13`).

**Pane reads (all console panes)**
- CON-R20 Every pane SHALL read through `PaneReads`: latest read wins; a refresh mid-read
  supersedes it; a read a write overlapped reads again after it settles. Never hand-roll a
  request counter.
- CON-R21 A refresh SHALL use `keepShown` (no skeleton flash), SHALL never turn a failure into an
  error or empty state, and SHALL never overwrite a draft with unsaved edits; a failed background
  refresh keeps the data and shows `RefreshFailedNotice`.
- CON-R22 A failed write SHALL restore what the server last confirmed, not what was on screen.
- CON-R23 Every load that starts SHALL end its loading state.

## 5. Invariants
- CON-I1 A duplicated selection would be the worst console bug; there is one
  (`docs/codebase-architecture-review-2026-10.md` §2).
- CON-I2 Joining on connect, before the token was read, joined nothing
  (`docs/sync-architecture.md` §46).
- CON-I3 Two consoles with one page identity bounced trainers to the trainee app
  (`docs/trainer-console-route-collision.md`).

## 6. Interfaces
`GET api/TrainerConsole/dashboard-kpis`, `GET api/TrainerConsole/roster`; hub
`JoinTrainerGroup`, event `ClientDataChanged`; `TrainerConsoleHome`, `TrainerConsoleShell`,
`TrainerDashboardScreen`, `ClientSwitcher`, `ConsoleLiveUpdates`, `PaneReads`.

## 7. Non-functional
- Desktop keyboard shortcuts and hover gated by platform (`UI-R13`).
- No backplane: several API instances can miss an event (CON-R17 covers it).

## 8. Acceptance criteria
- Given a client logs a meal, the trainer's Nutrition pane refreshes within ~1–5 s without a
  skeleton (CON-R15, CON-R16, CON-R21).
- Given a write for client A answers after switching to B, B's pane is unchanged (CON-R7).
- Given the background refresh fails, the old data stays with a notice (CON-R21).

## 9. Open questions
- Q-CON-1 `TrainerDashboardKpisDto.AlertCount` is never set by `TrainerRosterService` (always 0).
  What is an "alert" meant to be (low adherence, plan running out, missed check-in), or should the
  field go?
- Q-CON-2 `trainer-console-spec.md` (named in CLAUDE.md as the full console spec) doesn't exist in
  the repo. Was it removed (and should CLAUDE.md point here instead), or is it elsewhere?

## 10. Sources
`docs/sync-architecture.md` part four, `docs/trainer-console-loading.md`,
`docs/trainer-console-roster-layout.md`, `docs/trainer-console-route-collision.md`,
`docs/plan-copy-roster-and-prices.md`, the design handoff README ("State Management").
