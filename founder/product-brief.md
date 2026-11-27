<!-- /product-brief · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Product brief: ForgeForm

**The idea in one sentence:** ForgeForm is one fitness app for training and nutrition, used on its own or with a coach, and a browser console where German-speaking trainers coach from what their clients log.

## 1. Problem statement

**Trainers (Jana):**
- Each client's week is spread across WhatsApp, a spreadsheet, a separate nutrition app and the camera roll.
- Before every weekly check-in the trainer rebuilds it by hand: about 6 hours a week for 18 clients (persona estimate).

**Solo users (Lukas):**
- People who lift and count calories use two apps that don't know about each other, and often pay for both.
- The big calorie app puts the barcode scanner behind its paywall ([Recurdash](https://recurdash.com/subscription-pricing/myfitnesspal)).
- Lifting apps don't track food.
- So nobody sees, in one place, whether the calories are working and the strength is holding.

## 2. Target audience

- **Console:** independent personal trainers in Germany with 5 to 30 clients, coaching in person and online, who lose their Sunday evening to check-ins.
- **App:** German-speaking gym-goers aged 20 to 40 who lift 3 or more times a week without a coach, track calories, and currently split that across two apps.

## 3. Value proposition

- **Console:** ForgeForm helps independent PTs see every client's training and nutrition in one console by reading it straight from the client's app. WhatsApp and spreadsheets depend on clients reporting back; ForgeForm shows what was actually logged.
- **App:** ForgeForm helps gym-goers who count calories track lifts and food in one app, with a free barcode scanner and 90 days of charts. Other apps split training and nutrition into two apps and two subscriptions.

## 4. Core features (all shipped; rechecked in a browser on 2026-11-27, see `founder/feature-check.md`)

**Shared**
1. **One account, phone and browser.** Offline logging that syncs to the web app at `app.forgeform.de`; English and German; no ads and no trackers; the database on the phone is encrypted. GDPR posture is part of the product. In the browser this is broken today: the web app's database no longer fits the browser's storage, so it can't save or show synced data (W1).
2. **Workout logging.** 873 built-in exercises in both languages, plans of 4 to 12 weeks, a rest timer and FitNotes import. Training is half the product.
3. **Food diary.** 7,140 verified foods from BLS 4.0, the German federal food database, in German and English. Barcode scanning on phones, in the app and in a phone's browser (Open Food Facts), meal templates and calorie and macro targets. Nutrition is the other half.

**Solo users**

4. **Progress and Pro.** 90 days of charts free. Pro (4.89 EUR a month or 49.99 EUR a year, 2-week trial) adds:
   - all-time history;
   - personal bests;
   - unlimited and year-long plans;
   - vitamins and minerals;
   - body measurements;
   - the weight and calorie correlation chart;
   - the adaptive calorie estimate.

   Without a reason to pay, the app has no revenue of its own.

**Trainers**

5. **Console: roster, programme library, session review.** Invite by link or code, build once and assign copies, and see every set with RPE. This is the coaching core.
6. **Nutrition targets and the pre-filled weekly check-in.** Targets, rest-day targets included, appear in the client's app. Check-ins arrive with sessions, calories, days on target and weight trend already filled in, plus the trainer's own questions. This is the differentiator.
7. **End-to-end encrypted chat with attachments.** It replaces WhatsApp for the coaching conversation.

## 5. Success metrics (first 90 days)

| KPI | Side | Type | Target |
|---|---|---|---|
| Activated trainers (3+ Active clients and 1+ programme in 14 days) | Console | Leading | 50 by 17 Jan 2027 |
| Invite redemption rate | Console | Leading | 60% |
| Organic solo installs from store search | App | Leading | 500 |
| Solo users logging 3+ days in their second week | App | Leading | 25% of installs |
| Paid: trainer licences and solo Pro subscribers | Both | Revenue | 12 licences, 15 subscribers |

## 6. Risks and assumptions (each under 500 EUR and 2 weeks)

1. **PTs switch for pre-filled check-ins.**
   - Test: 50 DMs with a check-in screenshot.
   - Pass: 5 onboarding calls.
2. **Solo users value one app for both training and nutrition.**
   - Test: a Play store listing experiment, "one app for training and calories" against "calorie counter with barcode scanner".
   - Pass: one wins by 20% or more on installs.
3. **The web app keeps a user's data.**
   - October's sync defect (D1) is fixed and verified. The rerun found a new one: since 23 November the browser can't store the app's database, so a new user's first plan fails and a client's history never appears (W1).
   - Test: after the fix, register in a fresh Safari profile on an iPhone, create a plan, log a meal, reload, and sign in on a second browser.
   - Pass: everything is still there after the reload, and on the second browser.
   - Cost: 0 EUR.
4. **The browser is good enough for iPhone users until an iOS app exists.**
   - Test: count iPhone share on trainer calls, then, once W1 is fixed, ask 3 iPhone clients to use the Home Screen web app for a week.
   - Pass: under 40% on iPhone, or the 3 still log in week 2.
   - The Android share of German phones was not checked this session; look it up before deciding.

## 7. Go-to-market snapshot

| Channel | Side | Estimated CAC (estimate) |
|---|---|---|
| Personal outreach to PTs plus onboarding calls | Console | 0 EUR, about 1 hour per activated trainer |
| Trainer invites (each trainer installs the app for their clients) | App | 0 EUR |
| Play Store search optimisation in German | App | 0 EUR; results in 1 to 3 months |

**Product-specific tactic:** when a solo user has logged for 4 weeks, show a single line, "Training with a coach? Ask them for an invite link." Coached clients bring their trainer into the console from the other side. The link fills in the join screen by itself (checked in the browser).
