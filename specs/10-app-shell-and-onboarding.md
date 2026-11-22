# App shell & onboarding — spec

Prefix `SHELL` · Status: as-built 2026-11-22 · Code: `lib/main.dart` (`_MyAppState`, `PostAuthHome`, `ProfileSetupGate`, `HomeScreen`, `_TraineeProNotice`), `lib/core/app_router.dart`, `lib/feature/onboarding/`, `lib/feature/settings/settings_screen.dart`, `lib/core/providers/{locale,theme}_provider.dart`, `lib/core/di/`

## 1. Purpose
Where a person lands and how they move: before sign-in, after sign-in by role, the trainee
app's tabs, the trainee profile setup, and Settings.

## 2. Scope
In: composition root, routing, the gates between sign-in and the first screen, the trainee
shell, onboarding, Settings, locale and theme.
Out: the console shell (`CON`), each tab's content (feature specs).

## 3. Domain model
- `AccessProvider.initialized` (cached flags loaded) vs `roleResolved` (server answered).
- `ProfileSetupPrefs`: completion per account; the legacy device-wide `onboarding_complete`
  is read, never written.
- Trainee tabs (`HomeScreen`): Dashboard, Food, Gym, Progress, Profile.
- Routes (`app_router.dart`): `/`, `/console/:section`, `/dashboard`, `/settings`,
  `/weight-tracking`, `/body-measurements`, `/progress-photos`, `/weight-goals`,
  `/meal-templates`, `/add-food`, `/trainer-console`.

## 4. Requirements

**Before sign-in**
- SHELL-R1 WHERE the platform is mobile, the app SHALL open on `WelcomeScreen` (what
  ForgeForm is, Sign in / Create account), which collects nothing. WHERE web, it SHALL open on
  the login screen.
- SHELL-R2 The register screen SHALL offer "For myself" (default) or "Coaching clients" and
  send it as `accountType`; the choice is permanent.

**After sign-in**
- SHELL-R3 `PostAuthHome` SHALL be the single place deciding where an authenticated user
  lands. Nothing SHALL push `HomeScreen` directly after auth.
- SHELL-R4 A trainer SHALL land in the console through `TrainerConsoleGate` (which checks
  `AccessProvider.isTrainer`, falling back to `HomeScreen`); `onExitConsole` ("My training")
  SHALL switch to the trainee app for the rest of the session without signing out.
- SHELL-R5 `ProfileSetupGate` SHALL show setup only WHEN `roleResolved` is true and the user
  is not a trainer. IF the role can't be resolved, setup SHALL be skipped.
- SHELL-R6 Setup SHALL be three pages: profile (name, age, height, sex), goals (activity,
  goal type, current and goal weight), daily calorie target. "Set up later" SHALL record
  completion.
- SHELL-R7 The starting weight from setup SHALL be queued for sync.
- SHELL-R8 A gate SHALL never take away a subtree it has already shown.
- SHELL-R9 `HealthConsentGate` (`LEGAL-R3`) and the email notice (`AUTH-R18`) SHALL sit
  before `HomeScreen`; a pending invite link SHALL open the join screen only from `HomeScreen`
  (`REL-R9`).
- SHELL-R10 WHILE a client's trainer is in grace, the trainee app SHALL warn them and offer
  their own Pro (`_TraineeProNotice`).

**Routing**
- SHELL-R11 The router SHALL redirect signed-out users to `/`, asking `isSignedIn` each time
  (`NET-R6`). The signed-out redirect drops the query string, so links that must survive it
  point at `/`.
- SHELL-R12 The web app SHALL read `#reset=` and `?invite=` from `Uri.base` in
  `_MyAppState.initState`, before the router exists. On the web `_handleDeepLink` SHALL
  ignore links.
- SHELL-R13 The two consoles (`/` and `/console/:section`) SHALL keep distinct page
  identities (`docs/trainer-console-route-collision.md`).

**Settings**
- SHELL-R14 Settings SHALL hold account, profile, appearance (theme, language), sync ("Sync
  now", `SYNC-R4`) and data export (free for everyone) sections, plus the Trainer Console
  entry for trainers.
- SHELL-R15 Theme and language SHALL be stored in synced settings (`user_settings`); a pull
  SHALL apply the server's theme over a clean row under `untracked`.
- SHELL-R16 A provider that reads settings at launch SHALL be reloaded after a pull, without
  waiting on `mounted`.

## 5. Invariants
- SHELL-I1 Pushing `HomeScreen` after auth dropped web trainers into the trainee app
  (CLAUDE.md).
- SHELL-I2 Gating on `initialized` flashed the trainee questionnaire at a trainer
  (`docs/onboarding-and-roles.md`).
- SHELL-I3 `ProfileSetupGate` swapping the console for a spinner built it twice per start
  (`docs/mobile-data-usage.md` §10).
- SHELL-I4 A sync write that wakes a push of itself reset every new device's theme
  (`docs/test-phone-findings-2026-10.md` §8).

## 6. Interfaces
`PostAuthHome`, `TrainerConsoleGate`, `ProfileSetupGate`, `HomeScreen`, `WelcomeScreen`,
`ProfileSetupScreen`, `SettingsScreen`, `LocaleProvider`, `ThemeProvider`, `sl` (get_it),
`rootContainer` (Riverpod, auth only).

## 7. Non-functional
- State: `provider` + `ChangeNotifier` everywhere except auth (Riverpod) and services in
  `get_it`.

## 8. Acceptance criteria
- Given a trainer's first sign-in with no cache, no profile-setup page is ever shown
  (SHELL-R5).
- Given a trainer taps "My training", the trainee tabs show and the session is kept (SHELL-R4).
- Given a cold start on the web with `?invite=ABC123` signed out, after sign-in the join
  screen opens with the code filled (SHELL-R12, `REL-R9`).

## 9. Open questions
- Q-SHELL-1 CLAUDE.md says "on web a trainer gets the console, everyone else the trainee app;
  other platforms reach the console from Settings". The code (`PostAuthHome`) and
  `docs/onboarding-and-roles.md` send a trainer to the console on **every** platform. Which
  is intended? (The spec follows the code; CLAUDE.md would need correcting.)

## 10. Sources
`docs/onboarding-and-roles.md`, `docs/trainer-console-route-collision.md`,
`docs/app-chrome-and-insets.md`, `docs/iphone-web-app.md`,
`docs/codebase-architecture-review-2026-10.md` §2.
