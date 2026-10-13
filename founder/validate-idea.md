<!-- /validate-idea · 2026-10-13 · input: (empty; idea from the repo, founder/competitor-matrix.md and founder/pricing-strategy.md) -->

# Validating ForgeForm

Assumption: the idea is ForgeForm as built. It's one app for logging strength training and food, used alone or with a personal trainer, plus a Trainer Console that trainers pay for. The market is German-speaking.
Assumption: most of it already exists (`founder/competitor-matrix.md`). So "before writing any code" here means before writing more code, and before spending on launch.

## 1. The 30-second assessment

The trainer problem is real. A trainer running 10 to 30 clients across WhatsApp, spreadsheets and a separate food app loses hours a week, and pays to stop. The non-trainer problem ("I use two apps") is mild: people tolerate Hevy plus YAZIO, and both have free tiers. You have a solid product aimed at two markets at once, and you have no distribution into either.

## 2. The five fatal questions

**Q1: Who is the customer, and would they pay today?**
- **Trainer: yes.**
  - Who: an independent personal trainer in Germany or Austria with 8 to 25 clients, mixing gym sessions and online check-ins, currently on WhatsApp and Excel or an English-only tool.
  - Willingness to pay: €39 to €89 a month, because competitors already charge $25 to $165 for the same jobs (`founder/competitor-matrix.md`).
  - The caveat: trainers on WhatsApp and Excel pay nothing today. For them the answer is "maybe", which counts as no until experiment 1 says otherwise.
- **Non-trainer: maybe, so no.**
  - Who: a German-speaking gym-goer, 20 to 35, who logs workouts and tracks protein.
  - Willingness to pay: €30 to €40 a year at most, because that's what they pay YAZIO (€29.99) or Hevy ($23.99) today. Most of them pay neither and stay on free tiers.

**Q2: Why hasn't someone built this already?**
- **Someone did, and it failed.** Under Armour bought MyFitnessPal for $475M in 2015 to sit beside Endomondo and MapMyFitness. It sold MyFitnessPal for up to $345M in 2020 and shut Endomondo down ([Pulse 2.0](https://pulse2.com/under-armour-sell-myfitnesspal-345-million-endomondo-shutdown/amp/); [Under Armour 8-K](https://www.sec.gov/Archives/edgar/data/1336917/000133691720000081/exhibit991december182020.htm)). Training and food as separate apps under one owner didn't add up to one habit.
- **Others chose one side on purpose.** Hevy stayed training-only and reached about $2M in annual revenue while bootstrapped ([Ottawa Business Journal](https://obj.ca/fitness-app-entrepreneur-pumped-by-hevys-progress-to-2m-in-annual-revenue/)). Trainerize sold to ABC Fitness in 2020 as a trainer-only tool ([BetaKit](https://betakit.com/fitness-tech-startup-trainerize-acquired-by-abc-financial/)).
- **What's different now:** less than you'd like. Hevy Coach proved that "clients get Pro free" sells to trainers. But Everfit shipped a German client app in April 2026, so the German head start is shrinking as you read this.

**Q3: What's the distribution advantage?**
- **The loop exists, but it's small.** Each paying trainer brings 3 to 30 clients into the consumer app. A client who stops being coached keeps their history and becomes a consumer Pro prospect. That's a real loop, and nobody in the competitor set has the consumer half of it except Hevy.
- **The weak point:** every trainer is acquired by hand. You have no audience, no community and no store ranking. The first 100 users means 10 trainers at 10 clients each, found through direct messages and gym visits.
- **The red flag:** the consumer side has no loop of its own. A non-trainer finds ForgeForm through the store or not at all, against Hevy and YAZIO, which have years of reviews.

**Q4: A big business, or a feature?**
- **Feature risk: high.** ForgeForm is roughly Hevy plus food logging. Food logging is one feature Hevy could add, and it's the move `founder/competitor-matrix.md` flags as the one to watch.
- **What €1M ARR needs (estimate):** 600 paying trainers at the €70 blended ARPU make €504,000 a year. 14,900 consumer subscribers at €2.80 net a month make another €500,000. At a 5% conversion rate, that's about 300,000 free users.
- **The ceiling:** Germany, Austria and Switzerland alone probably cap this at €1M to €3M ARR. That's a good bootstrapped business, not a venture one, unless it later expands beyond German. The number of personal trainers in Germany: Not found. Size it before raising.

**Q5: Can the founder build it?**
- **The code says yes.** Flutter on six targets, ASP.NET, Stripe, RevenueCat, end-to-end encrypted chat and offline sync are already built.
- **The hardest technical risk is sync trust, not features.** `docs/` holds post-mortems for duplicated sets, lost sets and reverted exercise order. A gym log that loses one workout loses its user.
- **The hardest operational risk is GDPR.** Food logs, body measurements and photos are special-category health data, so you need a privacy policy, a data processing agreement and a data-export answer before trainers sign up their clients.
- **Not a first-hire problem.** No expert is required to launch. The gap is selling to German trainers, which is time, not skill.

## 3. Idea scorecard

| Dimension | Score | Notes |
|---|---|---|
| Problem severity | 3 | Real for trainers, mild for non-trainers |
| Market size | 3 | German-speaking only, with an unsized trainer count |
| Willingness to pay | 3 | Trainers pay €39 to €89. Non-trainers expect €30/yr or free |
| Competition gap | 3 | Gap 1 is real, but Hevy is one feature away from it |
| Distribution | 2 | Trainer loop exists, but every trainer is a manual sale |
| Timing | 3 | Nothing new opens the market. Everfit's German launch narrows it |
| Founder fit | ? | Nothing in `founder/` says who you are |
| **Total** | **17/30 + ?** | |

With founder fit at 3, that's 20/35: the top of "significant concerns". With 5, it's 22/35: "promising but has gaps". Either way, the weakest dimension is distribution.

## 4. Validation experiments

**1. Will DACH trainers pay?**
- **Test:** independent trainers using WhatsApp or Excel today will start a card-required trial.
- **How:**
  1. List 30 independent trainers in one city from Instagram and Google Maps.
  2. Send each a 3-line message in German: the console, clients get Pro free, and the €29.25 founding Solo price.
  3. Offer a 15-minute screen-share demo.
- **Success:** 6 demos booked, 2 trials started with a card.
- **Time and cost:** 10 days, €0.

**2. Do coached clients log both training and food in one app?**
- **Test:** clients use one app for both, rather than logging workouts and skipping food.
- **How:**
  1. Put 2 trainers from experiment 1 on Free, with 3 clients each, for 14 days.
  2. Count the days each client logs a workout or a meal, using the queries in `founder/metrics-dashboard.md`.
- **Success:** 4 of 6 clients log on at least 10 of 14 days, and at least 3 of them log food on 7 or more days.
- **Time and cost:** 14 days, €60 in gift cards for the clients.

**3. Does "Hevy plus YAZIO in one app" pull non-trainers?**
- **Test:** German gym-goers want one app enough to sign up.
- **How:**
  1. Build a one-page landing page in German: "Training und Ernährung in einer App, €39.99 im Jahr", with an email signup.
  2. Spend €120 on Instagram ads aimed at German 20 to 35 year-olds interested in strength training.
- **Success:** at least 300 clicks and 8% of visitors leaving an email.
- **Time and cost:** 7 days, €120 plus €0 hosting.

## 5. The honest verdict

**Pivot it: sell to trainers first, and let non-trainers arrive through them.**

The product doesn't change. The angle does. Two markets at once with no distribution means neither gets enough of your time. Trainers pay more, convert on a demo, and each one brings 10 or more consumer users with them. The consumer app becomes what a client keeps when coaching ends. That's the half of gap 1 Hevy can't copy quickly, because Hevy would have to build food logging and win trainers who already chose a nutrition tool. Spend on consumer acquisition only if experiment 3 clears 8%.

**This week:** send the 30 messages from experiment 1. A trainer who books a demo needs the console at a URL, so put it on a public host first (`founder/competitor-matrix.md`). It's the one thing standing between a "yes" and a trial.

**One question for you:** what's your connection to the fitness world? Are you a trainer yourself, or do you know trainers in Germany or Austria? The answer moves founder fit, and with it the score, more than any other line here.
