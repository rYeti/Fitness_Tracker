<!-- market analysis · 2026-10-29 · input: go through the repo's app features; analyse the app in the current market; features that need refinement and missing features that would give a leg-up -->

# ForgeForm in the 2026 coaching-software market

Read with `founder/competitor-matrix.md` (who sells what, with sources) and `founder/pricing-strategy.md` (what to charge). This file covers what the repository ships today, where it stands against those competitors, what to fix and what to build.

## What ForgeForm ships today (from the repository)

**Client app (iOS, Android, desktop, web; English and German)**
- Workout plans with Free-choice or Cycle schedules, active-workout logging (weight, reps, RPE, set type, side, notes), personal bests, exercise progress graphs
- Food diary with barcode scanning, Open Food Facts and the BLS (German nutrient database), recent foods by meal, meal templates, micronutrients
- An adaptive calorie estimate from weight and intake (like MacroFactor's), and a weight and calorie correlation chart
- Weight log, body measurements, progress photos
- Weekly check-in with the figures filled in automatically, plus reminders
- End-to-end encrypted chat with photo, video, voice-note and document attachments
- Offline-first sync across devices

**Trainer Console (web)**
- Roster with KPIs, client detail, attendance chart, session review of every logged set
- Workout builder, programme library (build once, assign copies), plan schedules with "runs out" warnings
- Calorie and macro targets with separate rest-day targets, a meal template library, a micronutrient view
- Check-in inbox, progress photos, measurements, the trainer's own exercise demo videos
- Live updates while clients log; Stripe-billed plans with seat limits, a grace period and read-only lapse

## Where it stands

**Strengths competitors lack:**
1. **Nutrition is native.** Hevy Coach has none, and Trainerize relies on a MyFitnessPal sync that its own reviewers complain about. ForgeForm's food log, German database and rest-day targets are its deepest moat.
2. **Check-ins fill themselves in** from logged data, where others use forms the client fills in by hand.
3. **Privacy as a selling point.** Encrypted chat, consent recorded by the API, and a web app that contacts no third party before consent. In Germany that is a sales argument, not just compliance.
4. **Clients get Pro free on paid plans.** Only Hevy Coach matches this.

**Weaknesses a buyer will notice:**
1. **The Trainer Console is not on the internet.** `web.yml` builds the bundle but has no deploy step and no host has been chosen (`CLAUDE.md`, "Release pipelines"). The product you sell to trainers cannot be bought yet. This is the first thing to fix.
2. **No iOS release pipeline.** Only `android-release.yml` exists, yet the landing page copy says "iPhone or Android". If the app is not in the App Store, half of every trainer's roster cannot join.
3. **Price.** Solo at €59 for 10 clients is more than double Hevy Coach. See `founder/pricing-strategy.md`.
4. **No social proof:** no testers, reviews or usage numbers (`founder/facts.md`).
5. **Every competitor except Hevy Coach has wearable sync, habits, automation or client billing**; ForgeForm has none of the four.

## Features that need refinement

Ordered by effort, smallest first.

| # | What | Why it matters | Effort |
|---|---|---|---|
| 1 | **Add the adaptive calorie estimate to the paywall.** It sits behind `PremiumGate` (`progress_dashboard_view.dart:708`) but is missing from `PaywallScreen._features()`. | It is MacroFactor's headline feature, which MacroFactor sells at $11.99 a month on its own ([MacroFactor](https://macrofactor.com/workouts/price/)), and free users never learn it exists. `CLAUDE.md` requires every gated feature on that list. | Very low: one line and two ARB strings |
| 2 | **Settle Studio's seat count.** The code grants 100, while `founder/facts.md` says 200. | Whatever the landing page promises, Checkout must deliver. | Very low |
| 3 | **Invite by link, not only by code.** Today the client types a code by hand. `app_links` is already a dependency. | Every step a client takes before their first log loses some of them. A link that opens the store or the app with the code filled in removes the typing. | Low |
| 4 | **Trainer-defined check-in questions.** The check-in asks a fixed set of three questions. | Coaches have their own questions (sleep, stress, digestion, cycle). Kahunas and Trainerize sell exactly this. | Low to medium |
| 5 | **Media for built-in exercises.** The catalogue has an `imageUrl` column, but the seed in `assets/data` fills none. | Trainerize and Everfit ship libraries of demo videos. Trainers can upload their own today, but a new trainer starts with a library that has no pictures. | Medium (content licensing more than code) |

## Missing features that would give you a leg up

Ranked by how much each adds, divided by how long it takes.

**1. "Needs attention" alerts and nudges (low effort, high value).**
The roster already knows when a client last logged a session or a meal. Flag clients with nothing logged for 3 days, a missed check-in, or a calorie average 20% under target, and offer a one-tap nudge (a chat message or a push). Everfit sells this kind of automation as a $29/month add-on ([Coachway](https://coachway.io/articles/everfit-pricing/)). For ForgeForm it is a query and a badge on data you already hold, which makes it the cheapest way to save a coach time each week.

**2. Apple Health and Health Connect sync (medium effort, high value).**
Pull steps, sleep, resting heart rate and smart-scale weight into the app, and show them in the console and the check-in. Wearables topped ACSM's 2026 trend survey ([Polaris](https://www.polarismarketresearch.com/industry-analysis/fitness-app-market)), and Trainerize, Everfit and TrueCoach all have it ([FirstRep](https://firstrep.fit/blog/firstrep-vs-trainerize-vs-everfit)). One integration through each platform's own health store covers Garmin, Oura, Withings and Fitbit indirectly, without a separate deal with each brand. It also makes check-ins richer at no cost to the client. Health data from a third source needs its own consent line (`docs/legal-compliance-eu-de.md`).

**3. Daily habits (medium effort, medium value).**
Water, steps, sleep, "took creatine": items the trainer assigns and the client ticks off. Trainerize and TrueCoach both sell habits. Steps and sleep come for free once item 2 ships, so build it after that.

**4. Light branding (low to medium effort, medium value).**
Show the trainer's logo, name and accent colour in the client's app while the coaching relationship is active. Competitors charge €95 one-off (My PT Hub) or reserve a branded app for their top tier (Kahunas, TrueCoach). Doing this in your own app, rather than a white-label build per trainer, is cheap and gives you a reason to charge Pro tier prices.

**5. Client billing through Stripe Connect (high effort, high value for online coaches).**
Online coaches want to charge clients in the same place they coach them. Trainerize, Everfit and Kahunas all offer it. It is the feature that makes a coach unlikely to leave, because moving means re-billing every client. It is also a regulated payment flow (Stripe Connect onboarding, refunds, VAT on the coach's side), so ship it once at least 20 paying trainers ask for it, not before.

**6. AI weekly summary for the trainer (medium effort, distinctive, legally sensitive).**
Draft the trainer's check-in reply from the week's figures (not from chat, which is end-to-end encrypted and must stay unreadable). It is on-trend for 2026, but sending health data to an AI provider needs explicit consent, a processing agreement and, in the EU, a provider that stores data in the EU. Do it after items 1 to 3, and treat the consent design as part of the feature.

**Not now:** team accounts for gyms and group challenges. Both are large builds for a segment (gyms) where Trainerize, backed by ABC Financial, already owns the club software. Build them when a Studio buyer asks.

## Order of work

1. Deploy the console and confirm the App Store listing. Nothing else matters until a trainer can sign up and invite an iPhone user.
2. Paywall line, Studio seats, invite links (items 1 to 3 above): days, not weeks.
3. New prices and the founding-coach offer, then recruit 5 to 10 beta trainers in Germany.
4. "Needs attention" alerts, then health sync, then habits.
5. Client billing and AI summaries, once beta trainers ask for them.
