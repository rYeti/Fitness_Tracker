<!-- /founder:pricing-strategy · 2026-10-05 · input: trainer pricing (€29/€69/€179) seemed too cheap; then: the trainee price (€6.99/€49.99) seems a bit high -->

# ForgeForm pricing strategy

ForgeForm sells to two payers through two billing systems:

- **Trainees** buy ForgeForm Pro in the app (RevenueCat, Play first). Today: €4.89/month, €49.99/year, 2-week trial.
- **Trainers** buy a seat licence on the web (Stripe). Free 3 / Solo 10 / Pro 30 / Studio 100 seats. A paid licence gives every client Pro. **No prices are set yet.**

Third pass. The second raised the trainer ladder from €29 / €69 / €179, which was too cheap. This one lowers the trainee price, which was too high.

Assumption: German-first market (BLS food data, German copy, API in Frankfurt, `europe-west3`).
Assumption: trainer prices are net, with VAT added at checkout. Consumer prices include 19% VAT. Stripe Tax is not on yet, so that needs a code change (`docs/trainer-licensing.md`, "Tax").
Assumption: dollar prices converted at $1.15 per euro. The [actual rate on 2026-09-16](https://longforecast.com/euro-to-dollar-eur-usd-forecast-2017-2018-2019-2020) was 1.1469.
Assumption: no usage data. Every metric about your users is a `[placeholder]`.

## What changed for trainers

- The German competitors [Nutrilize](https://www.nutrilize.app/for-coaches/preise) and [Coachway](https://coachway.io/pricing/) cost about €110 a month for 10 clients. €29 was a quarter of that.
- Giving clients Pro is not a differentiator: [Hevy Coach gives clients Hevy Pro](https://hevycoach.com/pricing/) and every competitor's client app is free.
- Trainerize sells nutrition as an [add-on](https://www.trainerize.com/pricing/), so with nutrition it costs about €61 for 15 clients.
- Online coaching in Germany [costs a client €80 to €250 a month](https://coachway.io/de/was-kostet-online-coaching/), so €49 is 2% to 6% of a 10-client trainer's revenue.

## 1. Pricing model

Banded per-seat pricing with a free tier for trainers, and freemium flat pricing for trainees, because that is what `LicencePlanCatalog` and the paywall already do. No lifetime plans: sync, chat and attachments keep costing money.

## 2. Tier design

### Trainers (revised)

| | Free | Solo | Pro | Studio |
|---|---|---|---|---|
| Seats | 3 | 10 | 30 | 100 |
| Monthly, net | €0 | **€49** | **€99** | **€199** |
| Annual, per month (2 months free) | €0 | €41 (€490/yr) | €82.50 (€990/yr) | €166 (€1,990/yr) |
| Per seat, monthly | n/a | €4.90 | €3.30 | €1.99 |
| Console, chat, builder, nutrition and micronutrients | Yes | Yes | Yes | Yes |
| Pro for trainer and clients | No | Yes | Yes | Yes |
| Upgrade trigger | 4th client | 11th client | 31st client | 101st: talk to you |

### Trainees (revised: lower)

| | Free | Pro |
|---|---|---|
| Monthly | €0 | **€4.99** (today €4.89; earlier proposal €6.99) |
| Annual | €0 | **€34.99** (today €49.99), 42% off monthly, €2.92 a month |
| Trial | n/a | 2 weeks, unchanged |

Free keeps 1 plan, 3 meal templates, 10 custom foods and 90 days of history.

What German users pay for comparable apps, checked 2026-10-05 (search results only; check each in the German store before you publish):

| App | Monthly | Annual | What it covers |
|---|---|---|---|
| [FDDB Extender](https://www.appgefahren.de/fddb-extender-kalorienzaehler-fuer-iphone-und-ipad-271105.html) (DE) | €3.99 | €19.99 | Nutrition. Price from an older review, may have changed |
| [Hevy Pro](https://www.sensai.fit/blog/hevy-review-2026) | $2.99 | $23.99 (about €21) | Training. German price not found |
| [Strong PRO](https://apps.apple.com/de/app/strong-workout-tracker-gym-log/id464254577) (App Store DE) | €5.99 | €30.99 to €33.99 | Training |
| [Lifesum](https://nutrola.app/en/blog/why-is-lifesum-so-expensive-now) | €8 to €10 | about €49.99 | Nutrition |
| [YAZIO PRO](https://www.check-app.de/2025/05/14/was-kostet-yazio-2025-wirklich-nutzer-decken-preiswirrwarr-auf/) (DE) | €6.99 | €83.90 list; users report €30 to €67 after promotions | Nutrition |
| [MacroFactor](https://arvo.guru/vs/macrofactor) | $11.99 | $71.99 (about €63) | Nutrition, adaptive coaching |
| [Fitbod](https://arvo.guru/vs/fitbod) | €15.99 | €95.99 | AI training plans |

You're right, for three reasons:

1. **€6.99 a month is the market leader's list price.** YAZIO has recipes, fasting plans and an iPhone app. ForgeForm Pro unlocks history, personal bests, unlimited plans, micronutrients and export, on Android only.
2. **€49.99 a year is above what YAZIO users actually pay** (€30 to €67 after its constant promotions) and above every training-only tracker (€21 to €34).
3. **Trainers are where the money is.** One Pro-tier trainer brings in as much as 46 annual subscribers.

€34.99 a year matches Strong, sits a bit above Hevy and FDDB because ForgeForm covers training and nutrition, and well under YAZIO and Lifesum. Monthly stays at €4.99 so annual is a 42% saving and the obvious pick.

Don't go down to FDDB's and Hevy's €20 to €24: at €19.99 a trainee brings in €1.19 a month after VAT and Play's fee, and the free tier already serves people who won't pay.

## 3. Competitive pricing context

Checked 2026-10-05 by web search (vendor pages are blocked from this session). Check each on the vendor's site before you publish.

What a trainer pays per month, in euros:

| | ~10 clients | ~30 clients | ~100 clients | Nutrition |
|---|---|---|---|---|
| **ForgeForm (proposed)** | **€49** | **€99** | **€199** | Included, with micronutrients |
| [Trainerize](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives) with nutrition | €61 (15) | €108 | €235 | Add-on |
| [TrueCoach](https://coachway.io/articles/truecoach-pricing/) | €61 (20) | €143 (50) | Custom | Via MyFitnessPal |
| [PT Distinction](https://coachway.io/articles/pt-distinction-pricing/) | €52 (25) | €78 (50) | Overage | Included |
| [Hevy Coach](https://coachway.io/articles/hevy-coach-pricing/) | €22 | €78 (50) | €139 | None |
| [Everfit](https://everfit.io/pricing/) | €17 (5) | n/a | €139 | Pro tier |
| [Kahunas](https://coachway.io/articles/kahunas-review/) | €30 (25) | €60 (50) | €86 (unlimited) | Logging only |
| [My PT Hub](https://coachway.io/articles/my-pt-hub-pricing/) | €91 (unlimited) | €91 | €91 | Add-on |
| [Nutrilize](https://www.nutrilize.app/for-coaches/preise) (DE) | €110 | Estimate: €240 to €270 | Estimate: €500+ | Core |
| [Coachway](https://coachway.io/pricing/) (DE) | €114 | €294 | €924 | Included |

Nutrilize estimates: its per-client price (€9 at 20 clients, €5 at the top band) times client count.

Where ForgeForm sits:

- **Solo at €49:** below the training-and-nutrition bundles (€52 to €114); above only the training-only tools.
- **Pro at €99:** below Trainerize with nutrition (€108), above PT Distinction and Hevy Coach (€78 for 50).
- **Studio at €199:** **the weakest price.** Unlimited plans cost €86 to €91 and include payments or a branded app. If Studio trainers resist, drop it to €179 first.

**Missing in ForgeForm:** client billing, a branded app, a video library, check-in forms. That's why it stays under Nutrilize and Coachway. **Only in ForgeForm:** a German app on the BLS food database, EU hosting, end-to-end encrypted chat, and a tracker the client keeps after coaching ends.

## 4. Unit economics

Fees: [Stripe EEA cards 1.5% + €0.25](https://support.stripe.com/questions/pricing-updates-for-businesses-based-in-the-european-economic-area-(eea)), [Stripe Billing 0.7%](https://erpresearch.com/erp-add-ons/billing-subscriptions/stripe-billing/pricing).

| Tier | Price | Card fee | Billing fee | You keep / mo |
|---|---|---|---|---|
| Solo | €49 | €0.99 | €0.34 | **€47.67** |
| Pro | €99 | €1.74 | €0.69 | **€96.57** |
| Studio | €199 | €3.24 | €1.39 | **€194.37** |

Estimate: each coached client costs €0.10 to €0.30 a month to run, more than a solo trainee because of chat sockets kept open on Cloud Run and attachments stored in R2. A full Studio roster is therefore €10 to €30 a month, and gross margin stays above 80% on every tier. Check this against `[Cloud Run + database bill] ÷ [active coached clients]`.

Break-even: at an estimated €50 a month in fixed costs, **one Solo trainer covers it.** A Pro-tier trainer brings in €96.57 a month, as much as 46 trainees on annual Pro, and puts 30 people in the app.

Trainees: €34.99 a year is €29.40 after 19% VAT and €24.99 after Play's [15% on subscriptions](https://appleinsider.com/articles/21/10/21/google-play-drops-all-subscription-commissions-to-15-from-day-one), so **€2.08 a month**. €4.99 monthly keeps **€3.56**. Running cost is an estimated €0.05 to €0.20 per user, so margin stays above 90%. At €50 a month in fixed costs, 24 annual subscribers break even.

## 5. Pricing psychology

- **Anchor on the trainer's revenue:** "€49 a month: less than one client's monthly fee."
- **Pro is the target tier.** It gives 3x Solo's seats for 2x the price, at €3.30 a seat instead of €4.90. Mark it "Most coaches".
- **Annual is "2 months free"**, the same framing [TrueCoach](https://help.truecoach.co/en/articles/3483326-billing-frequency) and Everfit (16%) use. On each tier card, show the price as "€41/mo, billed yearly". `licence_screen.dart` still shows no price at all, so a trainer first sees it at Stripe Checkout. Fix that first.

## 6. Launch vs. scale

- **Founding-coach offer:** 40% off for 12 months for the first 25 paying trainers, which puts Solo at €29, Pro at €59 and Studio at €119. Your first-pass prices become the launch discount instead of the list price. Set it up as a Stripe coupon so `TierForPrice` still maps every subscription.
- **Trial:** keep 14 days with a card (it blocks the loophole). If trial starts are low, extend to 30 days, still with a card.
- **Grandfathering:** founding coaches get 60 days' notice, then list price. List-price coaches keep their price for 12 months after any increase.
- **When to raise or restructure:**
  1. Trial-to-paid above 40% across 30 trials: raise Solo to €59.
  2. More than 30% of Free trainers stall at 3 clients: add a 5-seat tier at €25. A 4-client trainer paying €49 is the cliff to watch. Trainerize Pro 5 with nutrition costs about €39.
  3. Studio converts under half as often as Pro: drop Studio to €179.
  4. Once you build client billing or a branded app, move Solo to €79 or more.

## This week

1. Create the three Stripe prices plus annual prices and the founding coupon, then fill `STRIPE_PRICE_*`.
2. Show the price on each `_TierRow`, read from Stripe.
3. Change the €4.89 per-seat rule in `docs/trainer-licensing.md` to a €1.50 floor. Solo already sits at €4.90 a seat; the rule only matters for Pro and Studio.
4. In Play Console, set annual to €34.99 and monthly to €4.99 for new subscribers. Move existing subscribers to the new price too, so nobody pays more than a new user; a price cut needs no consent from them.
5. If your RevenueCat plan includes Experiments, test €34.99 against €39.99 annual for 4 weeks and keep the one with more revenue per paywall view.

Next: `/founder:landing-page` for the coach pricing page, and `/founder:go-to-market`.
