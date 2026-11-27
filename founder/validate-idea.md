<!-- /validate-idea · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Validate the idea: ForgeForm, two products in one

ForgeForm sells to two audiences from one codebase:

- **A. Trainers:** the Trainer Console, a browser workspace for coaching a roster. Paid by the trainer (Free 3 clients, then seat plans).
- **B. Solo users:** the ForgeForm app on its own, found in an app store, for people who train without a coach. It is free, with ForgeForm Pro at 4.89 EUR a month or 49.99 EUR a year and a 2-week trial (`docs/paywall-free-trial.md`, `docs/trainer-licensing.md`).

Assumption: there is one founder, a developer, who built both (the repo's history). Coaching network and marketing experience are unknown.

What the solo user gets today (`founder/feature-check.md`, rechecked in a browser on 2026-11-27):

| | Included |
|---|---|
| **Free** | Food diary with 7,140 verified German foods (BLS 4.0) and barcode scanning on phones, now in a phone's browser too (Open Food Facts) · 873 built-in exercises in English and German · workout logging with a rest timer · 1 own workout plan of 4 to 12 weeks · 3 meal templates · weight log · progress photos · 90 days of progress charts · FitNotes CSV import · offline use with sync to the web app · joining a coach by invite link · no ads |
| **Pro** | All-time and custom history · personal bests all-time and per plan · unlimited plans of up to a year · Free-choice workout mode · unlimited meal templates · weight and calorie correlation chart · adaptive calorie estimate · vitamins and minerals with your own tracked nutrients · body measurements |

## 1. The 30-second assessment

- **Trainer side:** a real, paid-for problem, sold by crowded English-led rivals. It wins only narrowly: German-speaking PTs, GDPR handled properly, and check-ins that fill themselves in.
- **Solo side:** a real need, but one of the most crowded app categories there is. YAZIO alone had about 2 million weekly active users in Germany in 2025 ([Sensor Tower, Q4 2025](https://sensortower.com/blog/2025-q4-unified-top-5-health-and-fitness-units-de-600af518241bc16eb8dce802)). Training and nutrition in one app at a fair price is a real gap. But "a better tracker" does not win app-store users without distribution.

The honest shape: **the solo app is the funnel and the safety net, and the trainer console is the business.**

## 2. The five fatal questions

**Q1: Who pays, and would they pay today?**
- **Trainers:** independent PTs with 5 to 30 clients already pay rivals $25 to $165 a month (`founder/competitor-matrix.md`). Yes.
- **Solo users:** someone who lifts 3 to 4 times a week and counts calories in a separate app. People do pay for each half today:

| App | Covers | Reported price |
|---|---|---|
| [Hevy Pro](https://www.sensai.fit/blog/fitness-app-pricing-free-tier-comparison) | Training | $23.99 a year |
| [Strong PRO](https://www.sensai.fit/blog/strong-app-review-2026) | Training | $29.99 a year |
| [FDDB Premium](https://www.mydealz.de/deals/1-jahr-fddb-premium-fur-1499eur-statt-3999eur-2737890) | Nutrition | 39.99 EUR list |
| [MyFitnessPal Premium](https://recurdash.com/subscription-pricing/myfitnesspal) | Nutrition | $79.99 a year |
| [MacroFactor](https://help.macrofactorapp.com/en/articles/393-how-macrofactor-subscriptions-and-bundles-work) | Both | $89.99 a year for both apps |

So willingness to pay is proven. Willingness to switch is not.

**Q2: Why hasn't someone built this?**
They have, on both sides:
- Trainer side: Trainerize, Everfit, Hevy Coach, TrueCoach, My PT Hub.
- Solo side: MacroFactor already bundles nutrition and training, and MyFitnessPal has 2026 pricing for a meal planner tier.

What is different for ForgeForm:
- German-first and GDPR-first in both apps;
- one subscription covers both training and nutrition, at 49.99 EUR a year;
- a free tier that includes barcode scanning, which MyFitnessPal charges for ([Recurdash](https://recurdash.com/subscription-pricing/myfitnesspal));
- a path from solo user to coached client with no app switch.

**Q3: Distribution**
- **Trainers:** manual outreach. Each trainer brings 3 to 30 app users at no cost, which is the best channel the solo app has. Since November the invite is a link, so a client no longer types a code. On an iPhone that link opens the web app, which W1 currently leaves empty.
- **Solo users:** the app store's own search, ratings and German keywords, plus the website's new page for people who train alone (`forgeform.de/app`). That is slow and needs reviews, and you have none yet.
- **The loop is one-way today.** A coached client never becomes a reason for a solo user to find ForgeForm, because nothing in the app lets a solo user find a coach.

**Q4: Big business or feature?**

| Side | Target | Arithmetic |
|---|---|---|
| Trainers | 1M EUR ARR | about 926 trainers at 90 EUR a month (1,000,000 / 1,080) |
| Solo users | 1M EUR ARR | about 20,000 paying subscribers at 49.99 EUR, before the store's commission |

Estimate for solo: at a 2% to 5% conversion from active free users, 20,000 subscribers needs 400,000 to 1,000,000 active users. That is YAZIO-scale distribution. Solo alone is unlikely to reach it without paid acquisition.

**Q5: Can the founder build it?**
Yes, and fast. In the five weeks since the first browser check:
- the two defects that would have hurt solo users first are fixed and verified: plans with a rest day now sync (D1), and new users no longer see invented weights (D2);
- the console and website are hosted at `app.forgeform.de` and `forgeform.de`;
- invite links, a barcode scanner in a phone's browser and custom check-in questions shipped;
- a security review's findings were fixed, and the device database is now encrypted.

The rerun found one new blocker, W1. Since 23 November the web app can't keep its own data: its database outgrew the browser's storage. A new user's first plan fails to save, and a client's synced history never appears. That matters because the web app is now the iPhone route. It is a storage change, not a redesign, but it has to come first.

The remaining gaps are:
- W1;
- iOS as a real app (the browser route is the stopgap);
- a public store listing (releases still go to the Play internal track);
- marketing.

## 3. Idea scorecard

| Dimension | Trainers | Solo users | Notes |
|---|---|---|---|
| Problem severity | 4 | 3 | Trainers lose hours a week; solo users juggle two apps |
| Market size | 3 | 4 | The PT count is unknown: Statista says no reliable total exists ([Statista](https://de.statista.com/statistik/daten/studie/664704/umfrage/personal-trainer-in-deutschland-nach-ort-der-dienstleistung)). Solo is millions of tracker users |
| Willingness to pay | 4 | 3 | Trainers pay for time back; solo users pay little and churn |
| Competition gap | 2 | 2 | Both crowded; the gap is German, GDPR and the bundle |
| Distribution | 3 | 1 | Solo has no channel beyond store search yet |
| Timing | 3 | 2 | January intake for trainers; New Year downloads for solo, but rivals spend most then |
| Founder fit | ? | ? | Strong builder; marketing reach unknown |
| **Total (founder fit 3)** | **22/35** | **18/35** | Trainers: promising. Solo: significant concerns |

## 4. Validation experiments (under 2 weeks, under 200 EUR)

1. **Trainers switch for pre-filled check-ins.**
   - How: 50 personal DMs to German PTs, with one check-in screenshot.
   - Success: 10 yes replies and 5 onboarding calls.
   - Cost: 0 EUR.
2. **Solo users understand "training and nutrition in one app".**
   - How: run a Google Play store listing experiment with two short descriptions and two first screenshots: "Training and calories in one app" versus "Calorie counter with barcode scanner".
   - Success: one variant installs 20% better over 2 weeks.
   - Cost: 0 EUR. The experiment needs the listing to be public.
3. **Solo users pay.**
   - How: watch the first 100 organic installs through RevenueCat.
   - Success: 5 or more start the 2-week trial and 2 or more convert.
   - Cost: 0 EUR. Without 100 installs in 2 weeks, that is the finding.

## 5. The honest verdict

**Build it, with the trainer console as the business and the solo app as the funnel.** Don't spend money acquiring solo users until two things are true: iPhone users have a working route (W1 fixed, or an iOS app), and the store listing has 20 or more real ratings.

The most important thing this week:
1. Fix W1, and add a browser test that reloads after the first sign-in.
2. Make the Play listing public.
3. Send 10 trainer DMs. Every trainer you activate installs the app for 3 to 30 people, who then rate it in the store. That is how the solo side gets its first ratings for free.
