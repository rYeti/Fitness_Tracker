<!-- /feature-check · 2026-10-22 · input: use Playwright to go through both clients and check all the features, then rerun the founder skills with what was found -->

# Feature check: both clients, driven in a real browser

**How this was run:**
- The Flutter web bundle (`flutter build web --release --no-web-resources-cdn`) ran against a local API and Postgres, seeded with `e2e/tools/seed-review-data.mjs`.
- Chromium was driven through Playwright using the accessibility tree, the same way the e2e suite does.
- Desktop at 1440 × 900, and the console also at 390 × 844.

**Accounts:**
- Nina (trainer): on the Free plan first, then on Solo, set in the database because Stripe isn't configured locally.
- Robert: Nina's client.
- Lena: started with no trainer, as a solo user.
- Tobias: a new account registered for this check.

Screenshots are in `founder/feature-check/`. Every defect below was reproduced in the browser and then traced to the line of code or data that causes it.

**Limits of this check:**
- Web only. The Android app, the barcode scanner, push notifications, store purchases and Stripe checkout were not exercised.
- Demo videos were not verified: the button never appeared on the seeded programme.

## 1. What works, verified end to end

| # | Flow | Side | Result |
|---|---|---|---|
| 1 | Food search and logging | Solo | **7,140 verified foods from BLS 4.0** (the German federal food database, Max Rubner-Institut 2025) are bundled, with German and English names. "Magerquark" and "banana" both return exact matches. Logged in two taps; the decimal comma is accepted |
| 2 | Meal templates and custom foods | Solo | Create screen with batch weight and category; "Add a custom food" at the end of every search |
| 3 | Exercise library | Solo | 873 exercises with instructions, filtered by muscle group, fully German in German; custom exercises |
| 4 | Plan wizard | Solo | Name → Cycle (or Free choice) → Start date; 4/8/12 weeks free, 26/52 weeks locked |
| 5 | Active workout | Solo | Weight and reps per set, previous-set hint, 90 s rest timer (±15/30 s), set list, finish summary |
| 6 | Progress | Solo | Workout frequency, streaks, a per-exercise chart, calorie trend. Pro cards show a dimmed preview behind a lock |
| 7 | Weight, progress photos, measurements | Solo | Weight log works; photos are free; measurements are correctly locked for free users |
| 8 | Language | Solo | Switching to German translates the app, exercises and food names |
| 9 | Account and data | Solo | CSV and JSON export, withdraw health consent, delete account, legal links |
| 10 | Registration | Solo | Account type, health-data consent box; a 15-year-old is refused ("You must be at least 16 years old") |
| 11 | Invite and join | Bridge | A 12-character code valid 7 days holds a seat. A solo user redeems it under "Join a trainer" after a consent list of everything the trainer will see |
| 12 | History carries over | Bridge | After joining, the console showed the solo user's own plan, this week's session, today's food and her weigh-in, all logged before she joined |
| 13 | End-to-end encrypted chat | Both | Messages both ways in the browser, decrypted on the other side |
| 14 | Nutrition targets | Both | Separate training-day and rest-day targets. The client app shows "Set by your trainer · Rest day" (after a fresh sign-in, see D6) |
| 15 | Weekly check-in | Both | The client sees sessions, average calories against target, protein days and weight, already filled in, answers three questions and sends. The console marks it "To review" and badges the nav |
| 16 | Programme assign | Console | Per-client schedule, "Make it their current plan", "Each client gets their own copy" |
| 17 | Paid plan gives clients Pro | Both | After Nina went to Solo, Lena lost "Go Premium" and gained All Time, coach-tracked micronutrients and measurements |
| 18 | Console on a phone | Console | Bottom bar with Home, Chat, Workouts, Review and More; the check-in badge carries over |

## 2. Defects found

| # | Severity | What happens | Cause |
|---|---|---|---|
| D1 | **High** | A solo user who adds a rest day to a Cycle plan never syncs that plan's exercises or logged sets. The API refused `POST /api/Workout` **15 times** in this run ("EstimatedDurationMinutes must be between 1 and 1440"). The server copy of her workout has 0 exercises and 0 sets, so the trainer saw "No strength data" and a second device showed no exercise progress | `create_view.dart:251-257` saves the "Rest Day" workout with `estimatedDurationMinutes: 0`. It is the refused-dirty-row pattern from `docs/mobile-data-usage.md` |
| D2 | **High** | A new user who skips the profile questionnaire sees invented weight data: 85 kg, "-5.0 kg", 50% to goal. After her first real weigh-in (68.4 kg) the dashboard says **"-21.6 kg, 100%"** against a 90 kg start and an 80 kg goal she never set. A second device showed "Starting 80, Goal 70" for the same account | Defaults in `user_goals_provider.dart:22-24` (85/90/80) and `user_settings_dao.dart:59` (80) |
| D3 | Medium | Free users can switch on Free-choice mode, which the paywall sells as Pro | The plan wizard checks Pro (`create_view.dart:604-608`); the plan editor's switch doesn't |
| D4 | Medium | The console shows a plan "Started 21 Oct" that the client started on 22 Oct. It is one day early for every client east of UTC | `client_detail_screen.dart:400` formats the stored instant with `DateFormat`, not `ClientDayWindow`/`DisplayFormat`, against `docs/trainer-console-session-dates.md` |
| D5 | Medium | In the browser, "Upgrade" and every locked chip answer "No plans available." Pro bought in the Android store is not recognised in the web app (Tobias had an active RevenueCat entitlement and still saw "Go Premium"). Only trainer-granted Pro works on the web | Web blocks the RevenueCat SDK by design; the app reads store Pro only from the device |
| D6 | Medium (partly verified) | An already-open client app did not pick up new trainer targets within 5 minutes, including after "Sync now". A fresh sign-in did | Production relies on a "sync requested" push that wasn't configured locally; whether the web client gets one wasn't tested |
| D7 | Low (unconfirmed) | The dashboard says "Workout done · Full Body A" and "Rest day" at the same time | Seen after switching the plan to Free choice; not traced |
| D8 | Low | The roster didn't show a newly joined client until another section was opened; grid cards aren't buttons for screen readers (only table rows are) | |
| D9 | Low (copy) | "Scheduled for next days" (number missing, in `intl_en.arb:582`); "1 Days"; "158 Avg Calories" and "23 kcal/day" on one screen; a 15-word subtitle "Description & Duration" on the only path to adding exercises | |
| D10 | Sales / legal | The trainer plan picker shows no prices; a trainer first sees one on Stripe's page | `licence_screen.dart:352`, by design; PAngV wants the price before checkout |

**Not product defects:**
- The seed marks a session two days in the future as completed, which made the console's "Last: 25 Oct" and the 14% KPI disagree.
- `forgefrom.netlify.app` is spelled that way in every legal link, so it is probably the real subdomain. The proxy blocked a check.

## 3. What this changes for the plan

- **Fix D1 and D2 before any solo user arrives.** D1 breaks the three promises the plan sells:
  - sync across devices;
  - "your history comes with you";
  - the trainer seeing every set.

  D2 tells a new user something false about their body on the first screen.
- **The German food database is a strength, not a gap.** BLS 4.0 is the government's own dataset; FDDB's pitch is a German database too.
- **The bridge from solo to coached works,** including history, consent and Pro through the trainer's plan. It can be marketed once D1 is fixed.
- **The web can't sell solo Pro.** All solo revenue goes through Android until iOS or web billing exists.
