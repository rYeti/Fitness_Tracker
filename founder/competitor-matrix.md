<!-- /competitor-matrix · 2026-10-13 · input: (empty; product and customers from the repo and founder/facts.md, covering trainers and non-trainer users) -->

# ForgeForm competitor matrix

Assumption: ForgeForm has two customer groups, as `founder/facts.md` requires: independent personal trainers (the Trainer Console licence) and people who train without a trainer (the consumer app and consumer Pro). So the competitor set mixes coaching platforms and consumer trackers.
Assumption: the home market is German-speaking, since the app ships in English and German.

All prices were checked on 2026-10-13. The vendors' own pricing pages could not be reached from this environment, so every price comes from a dated third-party page. Prices are in the currency the source used.

## 1. Market landscape

**Hevy and Hevy Coach** (hevy.com, hevycoach.com)
- **Funding:** bootstrapped. The two founders own half each ([Ottawa Business Journal](https://obj.ca/fitness-app-entrepreneur-pumped-by-hevys-progress-to-2m-in-annual-revenue/)). One directory lists a $4M seed round, but no primary source confirms it ([StartupHub](https://www.startuphub.ai/startups/hevy)).
- **Pricing:**
  - Hevy Pro: $2.99/mo, $23.99/yr, or $74.99 lifetime ([SensAI, 2026](https://www.sensai.fit/blog/hevy-review-2026)).
  - Hevy Coach: $25/mo for 10 clients up to $160/mo for 100, with clients getting Hevy Pro free ([Coachway](https://coachway.io/articles/hevy-coach-review)).
- **Segment:** consumer lifters and solo coaches.
- **Differentiator:** "The free gym tracker millions use. Coach your clients in the app they already have."

**Trainerize** (trainerize.com)
- **Funding:** acquired by ABC Financial on 15 September 2020, terms undisclosed. ABC is backed by Thoma Bravo ([BetaKit](https://betakit.com/fitness-tech-startup-trainerize-acquired-by-abc-financial/)).
- **Pricing:** free for 1 client, $9 to $10 for 2, then from $23 to $25 for 5 clients up to about $250 for 200. Studio Plus is $248/mo per location. Advanced nutrition is a $20 to $45/mo add-on ([FitBudd](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives)).
- **Segment:** SMB (trainers, studios, gyms).
- **Differentiator:** "All-in-one coaching for trainers and gyms, connected to your club software."

**TrueCoach** (truecoach.co)
- **Funding:** raised a $2M round in July 2019 led by Eric Roza ([BizWest](https://bizwest.com/2019/07/19/boulder-fitness-tech-firm-raises-2m/)). It's now sold as "Xplor TrueCoach" ([G2](https://www.g2.com/survey_responses/xplor-truecoach-review-3094861)). The acquisition date in a primary source: Not found.
- **Pricing:** $29.98/mo for 5 clients, $69.98 for 20, $164.98 for 50, billed monthly ([QuickCoach](https://www.quickcoach.fit/truecoach-pricing-2026.html)).
- **Segment:** SMB (programming-focused coaches).
- **Differentiator:** "Program, track and message your clients in one simple place."

**Everfit** (everfit.io)
- **Funding:** about $900K on a convertible note in October 2019 ([CB Insights](https://www.cbinsights.com/company/everfit/financials)).
- **Pricing:** free for 5 clients. Pro is about $19/mo for 5 clients, rising to about $77 for 50 on annual billing. Automation is a $29/mo add-on ([QuickCoach](https://www.quickcoach.fit/everfit-pricing-2026.html)).
- **Segment:** SMB and solo coaches.
- **Differentiator:** "Coaching software that ships new features every month."

**MyFitnessPal** (myfitnesspal.com)
- **Funding:** owned by Francisco Partners. It was bought from Under Armour for up to $345M, and the deal closed on 18 December 2020 ([Under Armour 8-K, SEC](https://www.sec.gov/Archives/edgar/data/1336917/000133691720000081/exhibit991december182020.htm)).
- **Pricing:** Premium $19.99/mo or $79.99/yr ([Subger](https://subger.com/en/gb/service/myfitnesspal); unverified aggregator).
- **Segment:** consumer.
- **Differentiator:** "The biggest food database. Count calories and reach your goals."

**YAZIO** (yazio.com)
- **Company:** YAZIO GmbH, Erfurt, founded 2009, 51 to 100 staff ([Startbase](https://www.startbase.de/organization/yazio/)).
- **Funding:** Not found.
- **Pricing:** Pro is listed at €29.99/yr in Germany by deal posts ([mydealz](https://www.mydealz.de/deals/yazio-premium-fur-767eur-uber-vpn-turkei-2710415)). That's a third-party price; confirm it in the store.
- **Segment:** consumer, strongest in German-speaking countries.
- **Differentiator:** "Calorie counter and intermittent fasting, made in Germany."

## 2. Feature comparison matrix

ForgeForm's column says "Building" for every feature, because each one exists in the repo but the product isn't publicly launched.

| Feature | Hevy + Coach | Trainerize | TrueCoach | Everfit | MyFitnessPal | YAZIO | ForgeForm |
|---|---|---|---|---|---|---|---|
| Strength logging (sets, reps, weight) | Yes | Yes | Yes | Yes | Partial | No | Building |
| Food and macro logging built in | No | Partial (paid add-on) | Partial (MyFitnessPal link) | Yes | Yes | Yes | Building |
| Usable with no trainer | Yes | No | No | No | Yes | Yes | Building |
| Trainer web console | Yes | Yes | Yes | Yes | No | No | Building |
| Coached clients pay nothing | Yes | Unknown | Yes | Unknown | No | No | Building |
| Structured weekly check-ins | No | Unknown | Unknown | Yes | No | No | Building |
| Progress photos | Unknown | Yes | Unknown | Yes | Unknown | Unknown | Building |
| Body measurements | Unknown | Yes | Partial | Yes | Unknown | Unknown | Building |
| Trainer sets the client's calorie and macro targets | No | Partial (add-on) | Unknown | Unknown | No | No | Building |
| End-to-end encrypted chat | Unknown | Unknown | Unknown | Unknown | No | No | Building |
| German-language app | Unknown | Unknown | Unknown | Yes (since April 2026) | Unknown | Yes | Building |
| Free tier for trainers | No | Yes (1 client) | No | Yes (5 clients) | No | No | Building (3 clients) |

Sources for the cells that aren't from the landscape links:
- Hevy Coach has no nutrition and no structured check-in ([Coachway](https://coachway.io/articles/hevy-coach-alternatives)).
- Trainerize's photos and measurements ([ProMealPlan](https://www.promealplan.com/en/blog/trainerize-review-2026)).
- TrueCoach's nutrition comes through MyFitnessPal, and its clients use it free ([ProMealPlan](https://www.promealplan.com/en/blog/truecoach-review-2026)).
- Everfit's nutrition, forms and photos ([Everfit](https://everfit.io/nutrition)), and its German client app ([Everfit blog](https://blog.everfit.io/tag/everfit)).

## 3. Positioning gaps

**Gap 1: one app that works before, during and after coaching**
- **What's missing:** consumer apps (Hevy, MyFitnessPal, YAZIO) don't do both training and food. Hevy does training only; MyFitnessPal and YAZIO do food. Coaching platforms (Trainerize, TrueCoach, Everfit) only work with a trainer. Nobody in the set covers training and food, with a trainer and without one.
- **Why it matters:** a non-trainer user can start alone and later hire a trainer without switching apps or losing history. A trainer's client keeps everything when the coaching ends, and stays a consumer Pro prospect.
- **Difficulty:** high (two products plus sync). ForgeForm has already built it.
- **Head start (estimate: 12 months or more):** Hevy would need a food database and logging. MyFitnessPal and YAZIO would need strength logging and a coaching console. Each is a product, not a feature.

**Gap 2: German-first coaching**
- **What's missing:** a coaching platform built in German from day one. Everfit's German client app only arrived in April 2026, and Trainerize's German support was not found. YAZIO is German but has no coaching.
- **Why it matters:** many DACH clients won't use an English app for daily food logging.
- **Difficulty:** low to medium. ForgeForm already has its full l10n.
- **Head start (estimate: 3 to 6 months):** short, because Everfit is shipping localisation now.

**Gap 3: private trainer and client chat**
- **What's missing:** no competitor documents end-to-end encrypted messaging. They're marked Unknown, not No, because none says either way.
- **Why it matters:** clients send progress photos and talk about weight and health, and EU users are sensitive about who can read that.
- **Difficulty:** high to add to an existing chat. ForgeForm has it (`docs/chat-encryption.md`).
- **Head start (estimate: 12 months or more):** encryption removes server-side search, AI summaries and moderation that competitors already sell.

## 4. Threat assessment

**1. Hevy: High**
- **Resources:** bootstrapped and profitable-minded, at $2M annual revenue in the Ottawa Business Journal report. RevenueCat's 2M-download interview shows the size of its consumer base ([RevenueCat](https://www.revenuecat.com/blog/growth/guillem-ros-hevy-podcast)).
- **Overlap:** highest. It's on both sides, consumer and coaching, already gives coached clients Pro free, and has the cheapest coach pricing.
- **Speed:** iOS version 3.0.11 was out by May 2026 ([App Store history](https://scout.appaloosa.io/en/apps/ios/com.hevyapp.hevy/history)).
- **Missing piece:** nutrition. Reviews also call its browser coaching side weak ([Capterra](https://www.capterra.com/p/10015732/Hevy-Coach/)).

**2. Everfit: Medium-high**
- **Resources:** small, with $900K known funding.
- **Overlap:** high on the trainer side. Nutrition, check-ins, photos, German, and a free tier larger than ForgeForm's.
- **Speed:** fastest in the set. Releases came in January, March, April, June and July 2026.
- **Missing piece:** it has no consumer app for people without a trainer.

**3. Trainerize: Medium**
- **Resources:** largest, through ABC and Thoma Bravo. It had 55 staff when acquired in 2020.
- **Overlap:** trainer side only, and nutrition costs extra.
- **Speed:** monthly roundups through 2026, including an AI workout builder in February ([Trainerize blog](https://www.trainerize.com/blog/category/company/upgrade-announcements/)).
- **Focus:** gyms and studios, not solo DACH trainers.

## 5. Strategic recommendations

- **Position to own:** German-speaking lifters who log both training and food, and the independent trainers with 3 to 30 clients who coach them. Same app, same account, before and after coaching. This is gap 1 plus gap 2, and it's a niche no competitor covers on both sides.
- **Feature to ship first: put the Trainer Console on a public web host.** Every row in the matrix says "Building", but the console has no host yet (`CLAUDE.md`, Web support), so trainers can only reach it from the mobile app's settings. Hevy Coach's weakest reviewed point is its browser side, and every coaching competitor sells a web console. Until yours is reachable at a URL, the trainer half of the positioning can't be sold.
- **Competitor to watch: Hevy.** It already has both sides and the Pro gift. Adding food logging is the one move that closes gap 1. Watch its App Store release notes each month for anything about nutrition or macros.
