<!-- /go-to-market · 2026-10-29 · input: use your findings, also use marketing:campaign-plan; launch ASAP, Germany/DACH first, €0 budget, no existing reach -->

# ForgeForm Trainer Console: go-to-market

Builds on `founder/market-analysis.md`, `founder/pricing-strategy.md` and `founder/competitor-matrix.md`. The first campaign is planned in detail in `founder/campaign-plan.md`.

Assumption: "€0" means no cash for marketing. Hosting and a domain for the console are a cost of having a product, not marketing, and are treated as already paid.
Assumption: the founder can give the launch about 10 hours a week.

## 1. Launch readiness check

**Is the product enough?** Yes. For a trainer coaching 3 to 10 clients, the feature set is wider than Hevy Coach's (it adds nutrition and pre-filled check-ins) and covers what Kahunas sells. What you need before telling anyone is **not features but these four things:**

1. **The console at a real address.** `web.yml` builds the bundle but nothing deploys it, and the website's "Invite your first client" button points at `app.forgeform.com`, which is not live (`docs/website-landing-page.md`).
2. **The Android app in the Play production track** (or an open test). A tag only publishes to the internal track (`docs/android-release.md`), and only listed testers can install from there. A trainer's clients would get "item not found".
3. **A plan for iPhone clients.** There is no iOS release. Stopgap: the trainee app runs in the browser (`PostAuthHome` sends non-trainers to it on web), so an iPhone client can log from Safari until the App Store build exists. Say so plainly in the beta invite.
4. **A real Impressum and privacy policy.** Both website pages are still drafts because the operator's name and address are missing (`docs/website-landing-page.md`). In Germany a commercial site without an Impressum risks a cease-and-desist letter (Abmahnung); `docs/legal-compliance-eu-de.md` has the detail.

**Are there enough people to reach?** No reliable count of personal trainers in Germany exists: Statista's only survey is from 2015 with 225 respondents ([Statista](https://de.statista.com/statistik/daten/studie/664704/umfrage/personal-trainer-in-deutschland-nach-ort-der-dienstleistung)). Estimate: the €2,000/month goal in `founder/pricing-strategy.md` needs about 35 paying trainers. Even if DACH has only 10,000 working trainers, that is 0.35% of them. Reach is not the constraint; trust is, because you have no testimonials yet.

**Biggest risk:** a trainer signs up, sends an invite, and the client can't install the app. One failed first invite loses the trainer and the story they tell other trainers. Fix items 1 to 3 before any public post.

## 2. Pre-launch (weeks -2 to 0)

**Audience building**

Where German personal trainers gather:

- **Instagram.** Most German online coaches sell through their own Instagram account. This is the main channel (see section 4).
- **LinkedIn**, for studio owners and established coaches who think of themselves as a business.
- **[r/personaltraining](https://www.reddit.com/r/personaltraining/)**, English, about 58k to 74k members ([GummySearch](https://gummysearch.com/r/personaltraining), [FitBudd](https://www.fitbudd.com/reddit-for-personal-trainers)). Good for feedback; few Germans.
- **[r/FitnessDE](https://www.reddit.com/r/FitnessDE/)**, German, about 387k members ([GummySearch](https://gummysearch.com/r/FitnessDE)). These are the *clients*, not trainers, so use it for feedback on the trainee app, never to sell the console.
- **In person:** freelance trainers who rent space in local gyms and Personal-Training studios in your city.

German Facebook groups for trainers: Not found in search. Search Facebook for "Personal Trainer" and "Online Coach" yourself, and join only groups with posts from the last week.

**Waitlist: no.** A waitlist needs an audience you don't have. Run **beta applications** instead: "Gründungs-Coach" places, the first 50 trainers get 40% off for as long as they stay subscribed (`founder/pricing-strategy.md` §6), free during the beta. The reason to apply is the price lock plus a direct line to the person building it. Collect applications with Netlify Forms, because the website is already on Netlify, so the form adds no new third party before consent.

**Posts to publish before launch:**

1. **LinkedIn (DE):** "Ich baue eine Coaching-App für Personal Trainer in Deutschland. Was nervt euch an Trainerize und Co.?" A question, no link. You are buying replies, not clicks.
2. **Instagram (DE), a carousel:** "Der Sonntagabend-Check-in in 5 Minuten statt 2 Stunden": a client's week as it looks in the check-in inbox. Uses your real UI.
3. **r/personaltraining (EN):** "Coaches who track client nutrition: how do you get the numbers? MFP screenshots, sync, or something else?" Pure discussion. Mention ForgeForm only if asked, which keeps you inside Reddit's self-promotion expectations ([Redship guide](https://redship.io/blog/reddit-self-promotion-rules)).
4. **LinkedIn (DE):** "Warum Gesundheitsdaten deiner Klienten nicht in WhatsApp gehören": GDPR, health data, and encrypted chat. Useful on its own; it ends with "Ich baue gerade etwas dafür, Beta-Plätze im Kommentar."
5. **Instagram (DE), a reel:** 30 seconds of a client logging a meal by barcode and the trainer seeing it seconds later.

**Assets**

- **Landing page:** already built in `website/` (DE and EN). Add a "Gründungs-Coach" section with the application form, and a line for iPhone clients.
- **Demo video:** one 90-second screen recording in German, no face needed. Invite code, a client logs a workout and a meal, the trainer sees the session and the macros, the check-in arrives filled in. Host it on YouTube, but link it rather than embedding it, so the website still contacts no third party before consent.
- **Social proof plan:** each beta trainer gets a 20-minute call in week 2 and week 4. Ask "What took you longest each week before, and what does now?" and quote the answer with permission. Never invent one (`founder/landing-page.md` §5).

## 3. Launch day

Three platforms fit. **Product Hunt and Hacker News don't:** their audience is English-speaking makers and developers, not German personal trainers, and a Product Hunt launch with no audience behind it finishes unseen.

- **LinkedIn (DE), Tuesday to Thursday, 10:00 to 12:00 CET.** Several 2026 guides agree on midweek late mornings and on links costing reach, so the link goes in the first comment ([Digital Applied](https://www.digitalapplied.com/blog/linkedin-algorithm-2026-engagement-strategy-guide), [Expandi](https://expandi.io/blog/best-time-to-post-on-linkedin/)). Format: a carousel (PDF) of 6 slides. Slides 1 and 2: the problem. Slides 3 to 5: one screenshot each (check-in, nutrition, chat). Slide 6: "50 Gründungs-Coach-Plätze". Reply to every comment within 90 minutes.
- **Instagram (DE).** The reel from pre-launch post 5, plus a story with a link sticker to the application form. DM every trainer who reacts.
- **r/personaltraining (EN).** Only if the subreddit's rules page allows it on the day; check its sidebar first, because moderators set their own rules ([Redship](https://redship.io/blog/reddit-self-promotion-rules)). Format: "I built a coaching tool where check-ins fill themselves in from the client's logs. Looking for 10 coaches to break it." Say you are the founder in the first line.

## 4. Post-launch growth (first 90 days)

**Channel ranking.** CAC is in founder hours, because the budget is €0. All figures are Estimates.

| # | Channel | Estimated CAC | Time to results | First action this week |
|---|---|---|---|---|
| 1 | **Instagram DMs to German online coaches** with 1k to 20k followers | Estimate: 50 personal DMs → 5 replies → 1 beta trainer, about 3 hours each | 1 to 2 weeks | List 50 coaches from hashtags like #onlinecoaching #personaltrainer #ernährungscoach; send 10 DMs a day that mention something specific from their profile |
| 2 | **In person at local gyms and PT studios** | Estimate: 1 beta trainer per 2 visits, about 2 hours each | 1 to 3 weeks | Visit 2 studios with freelance trainers; show the console on your phone, leave a card with the form's address |
| 3 | **Founder posts on LinkedIn (DE)**, 3 a week | Estimate: 5 to 8 hours per trainer at first, falling as followers grow | 6 to 10 weeks | Write the 5 pre-launch posts in one sitting |
| 4 | **PT educators and schools** (see partnerships) | Estimate: 10 hours to set up, then near zero per trainer | 2 to 3 months | Email 3 Instagram educators who train new PTs |
| 5 | **German comparison pages on the website (SEO)** | Estimate: 4 hours per page, then near zero | 3 to 6 months | Publish "Trainerize Alternative auf Deutsch" |

**Content.** Five pieces matching what German trainers search for:

1. "Trainerize Alternative auf Deutsch": an honest comparison table taken from `founder/competitor-matrix.md`. Website, then a LinkedIn carousel.
2. "DSGVO für Online-Coaches: wo die Gesundheitsdaten deiner Klienten liegen dürfen". Website, LinkedIn article, Instagram carousel.
3. "Wöchentlicher Check-in: Vorlage mit 3 Fragen". A free template that also shows the pre-filled check-in. Website, Instagram.
4. "Makros für Ruhetage vs. Trainingstage einstellen": a how-to that shows the rest-day targets. Website, Reddit r/FitnessDE as plain advice (no link).
5. "Was kostet Coaching-Software wirklich? Preise 2026 im Vergleich": prices from `founder/pricing-strategy.md` §3. Website, LinkedIn.

Write each piece once in German, then cut it into one carousel and one short post.

**Communities to join**

- [r/personaltraining](https://www.reddit.com/r/personaltraining/): answer nutrition and check-in questions twice a week.
- [r/FitnessDE](https://www.reddit.com/r/FitnessDE/): trainee-side feedback and German wording checks.
- [r/OnlinePersonalTrainer](https://www.reddit.com/r/OnlinePersonalTrainer/): small, about 1k members in 2025 ([GummySearch](https://gummysearch.com/r/OnlinePersonalTrainer)); low effort to watch.

**Partnerships**

1. **PT education providers** (IST-Studieninstitut, BSA-Akademie, KAF run B-licence courses for €749 to €1,398, per [fernstudi.net](https://www.fernstudi.net/weiterbildung/gesundheit/fitnesstrainer)). Offer graduates a free Solo plan for 3 months. New trainers have no tools yet, so there is nothing to switch from.
2. **Instagram educators who teach trainers business** (pricing, client acquisition). Offer 20% of revenue for 12 months for each trainer they refer. It costs nothing until it works.

**One tactic specific to ForgeForm: the reverse invite.** The trainee app is a free consumer tracker. Clients who already use it with a trainer on WhatsApp are the warmest route to that trainer. A "Share with my trainer" button that sends the trainer a console sign-up link with the client pre-linked turns every trainee into a salesperson. It is a small build on the existing invite flow; the invite link from `founder/market-analysis.md` comes first.

## 5. Launch metrics

| Metric | Day 30 | Day 60 | Day 90 | Tool | If below target |
|---|---|---|---|---|---|
| Beta applications | 15 | 35 | 60 | Netlify Forms | Double the DMs; rewrite the first line of the DM |
| Activated trainers (at least 1 client who logged 3+ days) | 5 | 12 | 25 | SQL on Active `TrainerClient` rows joined to logs | Call each stuck trainer; usually the client couldn't install |
| Clients who log 3+ days in their first week | 60% | 65% | 70% | Same query, by invite date | Fix onboarding before recruiting more trainers |
| Paying trainers (founding price) | 0 (beta is free) | 5 | 15 | Stripe dashboard | Ask each non-converter why, in a call, not a survey |
| Usable testimonials, with permission | 0 | 3 | 6 | A notes file | Schedule the week-4 calls before week 3 ends |

For a fuller setup, run `/metrics-dashboard`.

## 6. Budget

With €0 cash, the budget is **10 hours a week**:

| Activity | Hours per week |
|---|---|
| Instagram DMs and replies | 4 |
| LinkedIn posts and comments | 2 |
| One content piece (German) | 2 |
| Gym and studio visits | 1 |
| Beta trainer calls | 1 |

**Free:** everything above. **Worth paying for** once there is money: nothing before 10 activated trainers. Paid ads would send trainers to a product with no proof on the page.

**One spend under $200 with the highest return: a trade-visitor ticket to FIBO**, 8 to 11 April 2027 in Köln ([fibo.com](https://www.fibo.com/germany/)). The 2026 ticket was listed at €42 ([InStaff](https://en.instaff.jobs/exhibitions/2026/koeln/fibo-2026/16063)), plus a train ticket. It is the one place where hundreds of German trainers stand in one hall, and by April you will have 3 to 6 testimonials to show them. Go on a trade day, with the demo on your phone and the form's address on a card.
