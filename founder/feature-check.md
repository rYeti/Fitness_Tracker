<!-- /feature-check · 2026-11-27 · input: rerun with the current repo (main at 1840bf1), again driving both clients with Playwright -->

# Feature check: both clients, rerun on the current repo

**How this was run:**
- `main` at `1840bf1` (232 commits after the 22 October check), merged into this branch.
- The Flutter web bundle (`flutter build web --release --no-web-resources-cdn`, Flutter 3.47.9) against a local API (.NET 10) and Postgres.
- The seed script the e2e suite used to carry (`e2e/tools/seed-review-data.mjs`, restored from history for this run only).
- Chromium through Playwright:
  - desktop at 1440 × 900;
  - an emulated iPhone 13 with a fake camera, its `navigator.platform` set to "iPhone" so Flutter treats it as iOS.

**Accounts** (same as last time):
- Nina, trainer, on the Free plan.
- Robert, her client.
- Lena, solo until she joined Nina by invite link.
- Tobias, registered during this check.

Screenshots are in `founder/feature-check/`.

**Limits:**
- Chromium only, so Safari itself was not run.
- Not exercised: Android, push, Stripe, RevenueCat and email (none configured locally).
- Not rechecked: German, profile pictures, exercise images, demo videos.
- The local server has none of the 873 built-in exercises: production loaded them outside the repo (`docs/built-in-exercise-images.md`). So set sync was checked with a custom exercise.

## 1. New blocker: the web app can't keep its own data (W1)

**What happens.** In a fresh browser profile, which every new web or iPhone user has:

| Who | What they saw |
|---|---|
| Robert (client, seeded data on the server) | An empty dashboard: 0 kcal, no workouts, "No weight records yet". The server holds 7 days of meals, 7 weigh-ins and 15 sessions (screenshot 01) |
| Tobias (registered today) | His first plan won't save: "Save failed: QuotaExceededError: Failed to execute 'setItem' on 'Storage' ... exceeded the quota", shown raw in a snackbar. Nothing reaches the server (03) |
| Lena on an emulated iPhone | "No scheduled workouts", although her plan and today's finished session are on the server (05) |
| Lena after a reload | Food search finds none of the 7,140 bundled BLS foods and falls back to Open Food Facts. The app has recorded the food seed as done, so it never loads it again (04) |

The Trainer Console reads the API directly and works. But its clients on an iPhone or in a browser use exactly this app.

**Why.**
- The web build keeps its SQLite database in `localStorage` (`app_database_connection_web.dart:7`, drift's `WebDatabase`). Chromium allows about 5.2 million characters there (measured).
- Without foods the database is 1.67 million. With the 7,140 bundled foods and the 873 exercises it no longer fits.
- After that, every write fails when drift tries to persist it: the sync's pull, a new plan, a meal.

**When it started.** Commit `c229786` (23 Nov), "Ship every exercise description in full, in English and German". It grew `seed_exercises_data.dart` from 843 KB to 1.36 MB.
- The build just before it was served from this same setup: there the database with foods is 4.62 million characters, and Robert's data appears normally.
- So the margin was about 0.6 million characters before, and the change used it up.

**Proof it's the cause:** with the food seed skipped (its version pre-set in the profile), the same build shows Robert's 2,186 / 2,900 kcal, "Upper A" and 96.1 kg at once (02). The rest of this check ran that way.

**Why nothing caught it.**
- No test reloads a browser after the seeds have run.
- Compiling, the API tests and the e2e boot check all pass.
- On a phone, SQLite has no such limit.

**Direction, for you to decide:**
- Move the web database out of `localStorage` (drift offers IndexedDB storage and a WASM database).
- Record a seed as done only once its write has been saved.
- Show a sentence instead of the exception text.
- Add a browser test that reloads after first sign-in.

## 2. The October defects

| # | October finding | Now |
|---|---|---|
| D1 | A plan with a rest day never synced its exercises or sets | **Fixed.** Lena's Cycle plan with a rest day synced; the server stores the rest day at 1 minute, with no refusals in the API log. Her logged set (60 kg × 10) reached the server, and Nina's Client Detail shows it under "Strength progression" |
| D2 | Invented weights on a new account | **Fixed.** "No weight records yet". After a first weigh-in: "68.4 kg · No goal set yet. Tap edit to add one". The goal form shows only "e.g." hints (06) |
| D3 | Free choice ungated in the plan editor | **Fixed.** The switch now asks for Pro (07) |
| D4 | Console showed the plan start a day early | **Fixed.** "Started 27 Nov 2026", the day Lena started (10) |
| D5 | Web said "No plans available"; Android Pro not recognised | **Changed.** The message now says Pro is sold in the Android app and then works in the browser too. A web checkout through RevenueCat is built and stays off until the legal items in `docs/web-pro-billing.md` §6 are done. Android Pro on the web was not rechecked (no RevenueCat here) |
| D6 | Open app missed new trainer targets | Fixed in code ("Bring a trainer's targets to an app left open without push"); not rechecked |
| D7 | "Rest day" and "Workout done" together | **Not seen.** The dashboard showed "Upper ✓" alone |
| D8 | Roster missed a new client; grid cards not buttons | **Half fixed.** Lena appeared on Nina's roster within seconds (09). Grid cards still read as "progressbar" to a screen reader |
| D9 | Copy | **Fixed:** "Sessions are scheduled for 12 weeks from this date", "1 day". Tapping a plan opens its editor directly |
| D10 | No trainer prices before Stripe | Fixed in code: prices are read from Stripe. Not shown here because Stripe isn't configured, as designed |

## 3. New since October, verified

| Flow | Result |
|---|---|
| Invite link | The console offers "Copy link" and "Copy code". The link page offers "Open ForgeForm in your browser", and the app opens on Join a trainer with the code filled in (08) |
| Barcode scanner in a phone's browser | Opens the camera with the self-hosted reader, no blocked script (12). A desktop browser still says phones only, by design |
| Custom check-in questions | Per client, Standard or Custom, each with a rating or text answer (11) |
| Email confirmation | A gentle banner with Resend on every account; it blocks nothing |
| Registration | Unchanged: account type, health-data consent, date of birth |

## 4. Smaller findings

- "1 Sets" in the workout editor.
- The join screen's code field announces "No characters remaining" to screen readers.
- The seed marks a future session as completed ("Last: 30 Nov" on the roster). That comes from the seed, not the product.
- A server built from this repo has no built-in exercises, so a workout using one can't sync on a fresh test server. Production is unaffected, but no local or CI run can check this path.

## 5. What this changes for the plan

- **W1 comes before everything aimed at people without Android:**
  - the iPhone-through-Safari route on the website's `/app` page;
  - the invite link's "Open in your browser" button;
  - web Pro sales.

  Until it's fixed, an iPhone client a trainer invites sees an empty app.
- **The October blockers are closed:** D1 to D4 and D9 are fixed and verified. "Your history comes with you" and "your coach sees every set" held up end to end.
- **Hosting is done:** `forgeform.de` and `app.forgeform.de`. The launch list now centres on W1, iOS, the public Play listing and the web-billing legal items.
