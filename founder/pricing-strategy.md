<!-- /founder:pricing-strategy · 2026-10-05 · input: analyse pricing for ForgeForm from the app and repo (consumer Pro via RevenueCat, trainer licences via Stripe) -->

# ForgeForm pricing strategy

ForgeForm sells to two payers through two billing systems:

- **Trainees** buy ForgeForm Pro in the app (RevenueCat, Play first). Today: €4.89/month, €49.99/year, 2-week trial.
- **Trainers** buy a seat licence on the web (Stripe). Free 3 / Solo 10 / Pro 30 / Studio 100 seats. A paid licence gives every client Pro. **No prices are set yet.**

Assumption: German-first market (BLS food data, German copy everywhere, Cloud Run in `europe-west3`).
Assumption: consumer prices include 19% VAT. Trainer prices below are net, with VAT added at checkout. Stripe Tax is not on yet, so this needs a code change (`docs/trainer-licensing.md`, "Tax").
Assumption: no usage data. Every metric about your users below is a `[placeholder]`.

## The finding that matters most

`docs/trainer-licensing.md` says per-seat price should "stay near the €4.89 consumer Pro price" to stop people pooling. **That rule is wrong, and following it would price the console out of its market.** At €4.89/seat, Solo costs €49/month, Pro €147 and Studio €489. Hevy Coach charges $25 for 10 clients and Trainerize about $79 for 30 (sources below). No trainer pays 2x for a newer product.

Pooling is already expensive for the people doing it. The "trainer" must register a separate trainer account, pay with a card, and can read every member's food and training logs. Each member saves about €1 to €4 a month against buying Pro themselves. Replace the rule with a floor: **effective per-seat price never below €1.50**, and keep the two guards that work: Free grants no Pro, and Free is never a downgrade target.

## 1. Pricing model analysis

| Model | Fit (1-5) | Pros | Cons |
|---|---|---|---|
| Flat subscription | 4 (trainees) | Simple, what the paywall already sells | Doesn't scale with a trainer's business |
| Usage-based | 1 | Tracks cost | Trainers can't predict a bill; usage isn't your cost driver |
| Per-seat (banded) | 5 (trainers) | Matches the coaching market; already built (`LicencePlanCatalog`) | Bands create cliffs at 10 and 30 |
| Freemium | 5 (both) | Trainees find you free; Free trainer tier is the console's front door | Free limits must bite |
| Credits | 1 | None here | Confusing for a tracker |
| One-time | 2 | Hevy and Strong sell lifetime | Sync, chat and R2 attachments cost money forever |

Recommendation: **freemium flat subscription for trainees, freemium banded per-seat for trainers**, because that is what the code does and what the market expects. Skip lifetime because every user keeps costing server time.

## 2. Tier design

### Trainees

| | Free | Pro |
|---|---|---|
| Monthly | €0 | **€6.99** (from €4.89) |
| Annual | €0 | **€49.99** (unchanged, 40% off monthly) |
| Workout plans | 1 | Unlimited, up to 1 year long |
| Meal templates | 3 | Unlimited |
| Custom foods | 10 | Unlimited |
| History | 7, 30 and 90 days | All time, custom ranges, CSV export |
| Analytics | Weight chart | PBs, exercise graphs, weight vs calorie chart |
| Nutrients | Macros | Vitamins and minerals |
| Upgrade trigger | 2nd plan, 4th template, 11th custom food, looking back past 90 days | |

Raise monthly, keep annual. Today annual saves only 15% (€58.68 vs €49.99), which is too little to move people onto annual, and annual subscribers churn less. €49.99/year matches YAZIO, which only does nutrition. ForgeForm does both nutrition and training.

The third trainee "tier" is **coached**: Pro paid for by the trainer. That is the main growth loop, so it stays free to the trainee.

### Trainers

| | Free | Solo | Pro | Studio |
|---|---|---|---|---|
| Seats | 3 | 10 | 30 | 100 |
| Monthly (net) | €0 | **€29** | **€69** | **€179** |
| Annual (net, ~17% off) | €0 | €24/mo (€288) | €57/mo (€684) | €149/mo (€1,788) |
| Per seat/month | n/a | €2.90 | €2.30 | €1.79 |
| Console, chat, builder, nutrition | Yes | Yes | Yes | Yes |
| Pro for trainer and clients | No | Yes | Yes | Yes |
| Micronutrient pins | No (client needs Pro) | Yes | Yes | Yes |
| Self-serve | Yes | Yes | Yes | Yes; 100+ talks to you |
| Upgrade trigger | 4th client, or client data locked behind Pro | 11th client | 31st client | 101st client |

## 3. Competitive pricing context

All checked 2026-10-05. The vendor pages were blocked from this session, so these come from third-party summaries. Check them on each vendor's own page before you publish prices.

| Competitor | Price | Includes | ForgeForm sits |
|---|---|---|---|
| [Trainerize](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives) | Free 1 client; $23/5; ~$49/15; ~$79/30; $120/50 | Nutrition $20 to $45/mo extra, payments $10/mo | **Level** at 30 (€69 vs ~$79), with nutrition included where Trainerize charges extra |
| [TrueCoach](https://coachway.io/articles/truecoach-pricing/) | $29.98/5; $69.98/20; $164.98/50 | Training only | **Below**: Solo gives 10 seats for what TrueCoach charges for 5 |
| [Everfit](https://toolradar.com/tools/everfit/pricing) | Free 5 clients; Pro from $19/5; Studio from $105/50 | Free tier more generous than yours | **Above**, justified by client Pro |
| [Hevy Coach](https://coachway.io/articles/hevy-coach-pricing/) | $25/10; $50/25; $90/50; $160/100 | No nutrition; 30-day trial, no card | **Slightly above** (€29 vs $25 for 10, €179 vs $160 for 100); you add nutrition and client Pro |
| [YAZIO Pro](https://www.giga.de/artikel/yazio-welche-kosten-gibt-es-was-gibt-es-kostenlos/) (DE) | €49.99/yr | Nutrition only | **Level** on annual |
| [Hevy Pro](https://recurdash.com/subscription-pricing/hevy) / [Strong](https://apps.apple.com/app/id464254577) | $23.99/yr / $29.99/yr | Training only | **Above**: you cover both |
| [MyFitnessPal](https://recurdash.com/subscription-pricing/myfitnesspal) | $19.99/mo, $79.99/yr | Nutrition | **Below** |

The gap you can own: **training and nutrition coaching in one plan, with the client app paid for.** Trainerize charges extra for nutrition and Hevy Coach doesn't have it.

## 4. Unit economics check

Fees ([Play 15% on subscriptions](https://appleinsider.com/articles/21/10/21/google-play-drops-all-subscription-commissions-to-15-from-day-one), [Apple 15% under the Small Business Program](https://appbot.co/blog/app-developers-apple-google-small-business-programs/), [RevenueCat free under $2.5k MTR, then 1%](https://www-docs.revenuecat.com/pricing), [Stripe EEA cards 1.5% + €0.25](https://support.stripe.com/questions/pricing-updates-for-businesses-based-in-the-european-economic-area-(eea)), [Stripe Billing 0.7%](https://erpresearch.com/erp-add-ons/billing-subscriptions/stripe-billing/pricing)):

| Plan | Price | Net of VAT | Fees | You keep / mo |
|---|---|---|---|---|
| Trainee monthly €6.99 | 6.99 | 5.87 | 15% store | **€4.99** |
| Trainee annual €49.99 | 4.17/mo | 3.50 | 15% store | **€2.98** |
| Solo €29 | 29.00 | 29.00 | 0.69 + 0.20 | **€28.11** |
| Pro €69 | 69.00 | 69.00 | 1.29 + 0.48 | **€67.23** |
| Studio €179 | 179.00 | 179.00 | 2.94 + 1.25 | **€174.81** |

Estimate: running cost per active user is €0.05 to €0.20/month. Cloud Run scales to zero, and FCM, Open Food Facts and the BLS data are free. Two costs to watch: chat **SignalR sockets keep Cloud Run instances billed while connected**, and R2 attachment storage grows with every coached client. Gross margin is above 90% on every paid tier. Check the estimate against `[your Cloud Run + database bill]` ÷ `[monthly active users]`.

Break-even: fixed costs are `[database + Cloud Run baseline + Play/Apple developer fees, €/month]`. At an estimated €50/month, that is **17 annual trainees, or 2 Solo trainers**.

Target blended ARPU: one trainer on Pro with 20 clients pays €69 a month. Twenty trainees on annual Pro bring in €59.60. **Trainers are worth chasing first**, because each one also brings 10 to 30 people into the app.

## 5. Pricing psychology

- **Anchor on what clients get.** On the plan screen, under each tier: "Includes Pro for 10 clients (worth €41.70/month)". Right now `licence_screen.dart` shows seats and no price at all, so a trainer sees the price for the first time at Stripe Checkout. Show the price on the card.
- **Pro is the decoy target.** Pro gives 3x Solo's seats for 2.4x the price, and Studio's €179 makes €69 look moderate. Mark Pro "Most coaches".
- **Show annual as a monthly figure.** For trainers, "€24/mo, billed yearly · 2 months free". For trainees, "€4.17/mo · save 40%" next to €6.99. The paywall already preselects annual-with-trial (`_defaultPackage`), so keep that.

## 6. Launch pricing vs. scale pricing

- **Launch (first 90 days, trainers):** "Founding coach" price, 40% off for 12 months (Solo €17, Pro €41, Studio €107), limited to the first 25 paying trainers. Do it as a Stripe coupon, not a separate price, so `TierForPrice` still maps every subscription. The reason: you need trainer references and case studies more than revenue, and Hevy Coach gives 30 days free with no card.
- **Launch (trainees):** move to €6.99/€49.99 now. There is little to protect while the user base is small (`[current paying trainees]`).
- **Grandfathering:** current €4.89 monthly subscribers keep €4.89 for as long as they stay subscribed (Play's legacy price cohort). Founding coaches keep their discount for 12 months, get a 60-day notice, then move to list price.
- **When to raise prices:**
  1. Trial-to-paid above 40% across 30 trainer trials: raise Solo to €35.
  2. More than 30% of Solo trainers at 9 or 10 seats: add a 20-seat tier at €49 instead of discounting.
  3. Trainee annual conversion above 5% of monthly actives with churn under 4%/month: test €59.99/year on new users only.
  4. Pooling shows up (a paid licence where most clients never see a trainer message or workout): raise the per-seat floor, not the trainee price.

## What to do this week

1. Create the Stripe prices above (test mode, then live) and fill `STRIPE_PRICE_*`.
2. Change the €4.89 rule in `docs/trainer-licensing.md` to the €1.50 floor.
3. Show the price on each `_TierRow` (read from a new `GET` that returns Stripe's amounts, since prices stay out of code).
4. Set Play monthly to €6.99 for new subscribers.

Next skills that would use this: `/founder:landing-page` (the coach pricing page) and `/founder:go-to-market` (finding the first 25 founding coaches).
