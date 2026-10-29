<!-- /pricing-strategy · 2026-10-29 · input: ForgeForm, Flutter fitness tracker (trainee app) + Trainer Console (web) for personal trainers managing clients -->

# ForgeForm: pricing strategy

Assumption: current prices are in euros per month, as in `founder/facts.md`: Free 3 clients, Solo €59 for 10, Pro €119 for 30, Studio €239 for 200 (the code still grants Studio 100 seats).
Assumption: consumer ForgeForm Pro is €4.89/month or €49.99/year with a 2-week trial (`docs/trainer-licensing.md`, `docs/paywall-free-trial.md`).
Assumption: competitor prices come from `founder/competitor-matrix.md`, checked 2026-10-29 through third-party sources.

## Verdict on the current ladder

**Your Solo and Pro prices are too high for a product with no reviews, because at 10 and 30 clients you are the most expensive option on the market.**

| Roster | ForgeForm today | Cheapest named competitor | Others |
|---|---|---|---|
| 10 clients | €59 | Hevy Coach $25 | Kahunas $35 (25 clients), My PT Hub €59 (unlimited), TrueCoach $69.98 (20) |
| 30 clients | €119 | My PT Hub €59 (unlimited) | Kahunas $69 (50), Hevy Coach $90 (26 to 50), TrueCoach $164.98 (50) |
| 200 clients | €239 | Kahunas $99 (unlimited) | My PT Hub €215, Trainerize $250, Hevy Coach $250 |

The ladder comes from a rule in `docs/trainer-licensing.md`: keep the price per seat near the €4.89 consumer Pro price, so ten friends can't pool one "trainer" plan to get Pro cheaply. That rule costs more than it saves. Pooling means handing one person every pooled member's food and training logs, and it saves each member about €2 a month. Losing trainers to Hevy Coach at $25 costs the whole subscription. Drop the per-seat floor, and add a guard only if you see real pooling (paid accounts that never assign a programme or send a message).

## 1. Pricing model analysis

| Model | Fit | Pros | Cons |
|---|---|---|---|
| Flat subscription | 2 | Simple to explain | A 3-client trainer and a 100-client trainer pay the same, so you leave money on the table |
| Usage-based | 1 | Tracks value | Trainers can't predict the bill, and no competitor charges this way |
| Per-seat (client bands) | 5 | The market standard; seats are already built and enforced (`LicencePlanCatalog`) | Trainers churn when they cross a band |
| Freemium | 4 | The Free 3-client plan is how trainers try the product with real clients | Free users cost support time |
| Credits | 1 | None for this product | Confusing for trainers |
| One-time purchase | 1 | None | Servers, sync and chat cost money every month |

**Recommendation: banded per-client pricing with a free entry tier.** You have already built it, and trainers compare on "price for my roster size".

## 2. Tier design

Annual billing is 2 months free (17% off).

**Free: €0, up to 3 clients**
- Full console: builder, programme library, nutrition targets, check-ins, chat
- Clients use the free ForgeForm app (no Pro)
- Progress photos and measurements as each client's own plan allows
- No card needed
- Upgrade trigger: the fourth client, or a client asking why their app lacks Pro features

**Solo: €29/mo, or €24/mo billed yearly (€290), up to 10 clients**
- Everything in Free
- ForgeForm Pro for the trainer and every active client (worth €4.89 each)
- Adaptive calorie estimate and micronutrients for each client
- Exercise demo videos
- 14-day trial, card required (stays as today)
- Upgrade trigger: the 11th client

**Pro: €69/mo, or €57/mo billed yearly (€690), up to 30 clients** (the target tier)
- Everything in Solo
- 30 seats at €2.30 a seat against Solo's €2.90, so growing coaches see the saving
- Later features land here first: wearable sync, automation, client billing (see `founder/market-analysis.md`)
- Upgrade trigger: the 31st client

**Studio: €149/mo, or €124/mo billed yearly (€1,490), up to 100 clients; larger rosters by request**
- Everything in Pro
- Self-serve up to 100. Sales-led above that, because nothing in the product supports teams of coaches yet, and you should hear what gyms need before building it
- Upgrade trigger: a second coach on staff (not built yet)

Keep Studio at 100 seats as the code has it, rather than the 200 in `founder/facts.md`. At 200 seats, Studio undercuts Pro on per-seat price so much that 31-client coaches jump straight to it.

## 3. Competitive pricing context

All checked 2026-10-29 through third-party pages, since the vendor sites were unreachable from this session:

- **Hevy Coach**, $25 for 10 clients and $90 for 26 to 50, clients get Hevy Pro ([Trainera](https://trainera.fit/blogs/hevy-coach-pricing)). Sit **above** it: Solo €29 against $25, justified by nutrition, which Hevy Coach lacks.
- **Kahunas**, $35 for 25 clients, $69 for 50, $99 unlimited ([Coachway](https://coachway.io/articles/kahunas-pricing/)). Sit **between**: cheaper for small rosters, dearer at scale. Kahunas does not give clients a premium app.
- **TrueCoach**, $29.98 for 5, $69.98 for 20, $164.98 for 50 ([Trainera](https://trainera.fit/blogs/truecoach-pricing)). Sit **below**: same Pro price, with 10 more clients and nutrition included.
- **My PT Hub**, €25 for 3, €59 unlimited, €215 Ultimate ([Trainera](https://trainera.fit/blogs/my-pt-hub-pricing)). Sit **between**: its €59 unlimited plan is the anchor German buyers will compare against.
- **Everfit**, free for 5 clients, from about $19 for 5, plus $39/mo for meal plans ([Coachway](https://coachway.io/articles/everfit-pricing/)). Sit **at parity** once its add-ons are counted.

## 4. Unit economics check

All costs below are **estimates**; no real hosting bill was available.

- Fixed infrastructure (Cloud Run API, Postgres, domain): Estimate €50/mo.
- Storage per client (progress photos, demo videos, chat attachments with 45-day expiry): Estimate 0.5 GB, at $0.015 per GB-month on R2 ([Spendbase](https://www.spendbase.co/?p=35561)) ≈ €0.01/mo.
- Push notifications (FCM) and food data (Open Food Facts): €0.
- Stripe: 1.5% + €0.25 per charge on standard EEA cards ([Stripe, 2023](https://support.stripe.com/questions/pricing-updates-for-businesses-based-in-the-european-economic-area-(eea))).
- Pro for clients costs no store fee, because it is granted server-side, not bought through the stores.
- VAT: if the price shown includes 19% German VAT, net revenue is price ÷ 1.19.

| Tier | Price incl. VAT | Net of VAT | Stripe | Storage | Gross margin |
|---|---|---|---|---|---|
| Solo | €29 | €24.37 | €0.62 | 10 × €0.01 = €0.10 | (24.37 − 0.72) ÷ 24.37 ≈ 97% |
| Pro | €69 | €57.98 | €1.12 | 30 × €0.01 = €0.30 | ≈ 98% |
| Studio | €149 | €125.21 | €2.13 | 100 × €0.01 = €1.00 | ≈ 98% |

Break-even on the estimated €50 fixed cost: 3 Solo, or 1 Pro, or 1 Studio. A more useful goal: €2,000 a month net (Estimate; set your own number) takes about 35 trainers at a **target blended ARPU of €57 net** (about 60% Pro, 30% Solo, 10% Studio).

## 5. Pricing psychology

- **Anchor:** list Studio (€149) on the pricing page, but highlight Pro as "Most coaches choose this". Next to Studio, €69 looks modest.
- **Decoy:** Solo is the decoy. Show the price per client on each card (€2.90, €2.30, €1.49): a 9-client coach sees that Pro adds 20 clients for €40.
- **Annual framing:** "2 months free", not "17% off", shown as a monthly figure (€57/mo) with the yearly total underneath. German price rules (PAngV) want the total stated next to the period, so show both.

## 6. Launch pricing vs. scale pricing

- **Launch (first 90 days):** "Founding coach" offer for the first 50 paying trainers: 40% off any plan for as long as they stay subscribed (Solo €17, Pro €41). You have no reviews or testimonials (`founder/facts.md`), and the discount pays for feedback and quotes.
- **Grandfathering:** founding coaches keep their price for as long as their subscription continues; a cancellation ends it. Everyone else gets 60 days' notice of any increase and a final chance to lock in a year at the old price.
- **When to raise prices:**
  1. Trial-to-paid conversion is above 40% over 50 or more trials, a sign that price is not the obstacle.
  2. Fewer than 1 in 5 cancellations give price as the reason.
  3. After Apple Health / Health Connect sync and client billing ship: that is when Pro moves to €79, because it then matches Trainerize's feature list without the add-on fees.
