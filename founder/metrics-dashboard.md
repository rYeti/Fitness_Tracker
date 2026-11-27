<!-- /metrics-dashboard · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Metrics dashboard: ForgeForm

## 1. Stage

**Pre-launch, moving to post-launch (0 to 100 users) on both sides.** There are no trainers, testers, store ratings or subscribers yet (`founder/facts.md`). Measure engagement from the first user. Answer validation questions on calls.

## 2. The five metrics

**1. Activated trainers (console)**
- Definition: trainers with 3 Active clients **and** 1 assigned programme within 14 days of registering.
- Current: 0.
- Calculate from `TrainerLicence`, `TrainerClient` (Status Active), and plans with `assigned_by_trainer`.
- Target: 10 at day 30, 25 at day 60, 50 at day 90.
- Why: the one number that says a trainer moved their roster.
- If below: screen-share with 3 trainers and fix the step they stop at.

**2. Invite redemption rate (console to app)**
- Definition: invites redeemed within 7 days ÷ invites created.
- Target: 50%, 55%, 60%.
- Why: the bridge between the two products, and the measure of the iPhone gap. Invites are links now, so count redemptions, not codes typed.
- If below: ask trainers who didn't join. If iPhone is the reason, check W1 first (an iPhone client who joins through the web app sees an empty app until it is fixed), then iOS goes before any spend.

**3. Week-2 logging rate (solo app)**
- Definition: solo users (no trainer) who logged a workout or meal on 3 or more days in their second week ÷ solo users who registered that week.
- Target: 25%, 28%, 30% (estimate; no benchmark checked).
- Why: if solo users don't come back in week 2, store growth is wasted.
- If below: read the S4 email replies, and look at where week-1 users stopped (first workout? first scan?).

**4. Check-ins reviewed per active trainer per week (console)**
- Target: 2, 4, 6.
- Why: tests the differentiator.
- If below: ask whether trainers still check in on WhatsApp, and why.

**5. Paying customers: trainer licences and Pro subscribers**
- Definition: active paid Stripe subscriptions, plus active RevenueCat Pro subscriptions excluding trainer-granted Pro.
- Target:

| Day | Trainers | Subscribers |
|---|---|---|
| 30 | 0 | 3 |
| 60 | 3 | 8 |
| 90 | 12 | 15 |

- Trial-to-paid: 40% or more for trainers (the trial needs a card), 30% or more for solo (estimate).
- Why: proves both price lists.
- If below: call trainers who cancelled; for solo, test the paywall's first screen and the 90-day trigger.

## 3. Metrics to ignore

| Metric | Why it misleads | Track instead |
|---|---|---|
| Total installs | Many installs open once | Week-2 logging rate |
| Trainer signups | A trainer with no client is a visitor | Activated trainers |
| Total users (solo plus clients) | Mixes two products | Each side separately |
| Store page views | ASO noise | Install conversion from the Play Console, and ratings |
| Followers | Coaches and lifters follow anyone | DMs that become calls; reviews |

## 4. Tracking setup

The apps deliberately carry no analytics SDK. That keeps the web bundle free of third-party requests and needs no cookie banner. Read from your own systems.

| Need | Tool | Cost | Setup |
|---|---|---|---|
| Product analytics | SQL on production Postgres (read-only user) | 0 | 2 h |
| Store funnel, ratings, crashes | Google Play Console | 0 | 0 |
| Solo revenue | RevenueCat dashboard (free tier; terms not checked) | 0 | 0 |
| Trainer revenue | Stripe dashboard | 0 | 0 |
| Dashboard | A Google Sheet filled weekly from the SQL | 0 | 1 h |

**Events (read from data you already store):**

| Event | Source | Tells you |
|---|---|---|
| user_registered (account type) | User row | Which audience arrived |
| first_workout_logged | First session | Solo activation, step 1 |
| first_meal_logged / first_barcode_food | First meal food | Solo activation, step 2 |
| progress_week_2 | Logs on 3+ days in days 8 to 14 | Retention |
| paywall_viewed / trial_started / pro_purchased | RevenueCat | Solo conversion |
| trainer_registered | Licence row | Trainer funnel |
| invite_created / invite_redeemed | Relationship rows | Bridge |
| programme_assigned / targets_set | Plan and settings rows | Trainer value |
| checkin_submitted / checkin_reviewed | Check-in rows | Differentiator |
| solo_joined_trainer | Relationship whose client registered more than 7 days earlier | Solo-to-coached bridge |
| subscription_paid / relationship_ended | Stripe / rows | Revenue and churn |

**Health checks (not among the five, but read them every Monday):**
- **API validation refusals per day**, from the API log (`ValidationFailureLogging`). In October one refused workout was retried 15 times in an hour while the user saw nothing (D1, since fixed). A refused row never leaves the phone, so this number is the only sign of that kind of loss. Target: 0 recurring refusals.
- **New accounts with nothing on the server after 24 hours:** no plan, meal, session or weigh-in. The rerun found that in a browser nothing saves since 23 November (W1 in `founder/feature-check.md`), and the server sees no error at all, only silence. Split by platform if the data allows. Target: under 30% once W1 is fixed (estimate). A jump on the web side is the alarm.

**Attribution:**
- one landing URL per channel, counted in server logs;
- Play Console acquisition reports for the store;
- an optional "How did you hear about us?" field at registration.

## 5. Weekly review (Mondays, 15 minutes)

```
Week of: ___
Activated trainers: ___ (last week ___, target ___)
Invite redemption: ___% (target ___)
Solo week-2 logging: ___% (target ___)
Check-ins reviewed per active trainer: ___ (target ___)
Paying: ___ trainers / ___ Pro subscribers (target ___ / ___)
Store: ___ ratings, average ___

What worked: ___
What didn't: ___
One thing to try this week: ___
```

## 6. Investor-ready metrics

No raise is planned yet (`founder/fundraise-prep.md`). If one comes, investors will ask for:
- activated trainers and their week-4 retention;
- clients per trainer;
- solo D30 retention;
- trial-to-paid;
- month-on-month growth on each side.

Show cohorts ("8 of the first 10 trainers active at week 4"), never totals. Published benchmarks were not checked this session.
