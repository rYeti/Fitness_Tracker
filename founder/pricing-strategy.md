<!-- /founder:pricing-strategy · 2026-10-05 · input: re-check competitor prices with web search and re-evaluate; trainer pricing (€29/€69/€179) seems too cheap -->

# ForgeForm pricing strategy

ForgeForm sells to two payers through two billing systems:

- **Trainees** buy ForgeForm Pro in the app (RevenueCat, Play first). Today: €4.89/month, €49.99/year, 2-week trial.
- **Trainers** buy a seat licence on the web (Stripe). Free 3 / Solo 10 / Pro 30 / Studio 100 seats. A paid licence gives every client Pro. **No prices are set yet.**

Replaces the earlier version of this file: the trainer ladder of €29 / €69 / €179 was too cheap. Second pass below, with prices re-checked.

Assumption: German-first market (BLS food data, German copy, API in Frankfurt, `europe-west3`).
Assumption: trainer prices are net, with VAT added at checkout. Consumer prices include 19% VAT. Stripe Tax is not on yet, so that needs a code change (`docs/trainer-licensing.md`, "Tax").
Assumption: dollar prices converted at $1.15 per euro. The [actual rate on 2026-09-16](https://longforecast.com/euro-to-dollar-eur-usd-forecast-2017-2018-2019-2020) was 1.1469.
Assumption: no usage data. Every metric about your users is a `[placeholder]`.

## What changed on the second look

1. **The first pass missed the German competitors.** [Nutrilize](https://www.nutrilize.app/for-coaches/preise) (Hamburg, training and nutrition) charges €12.50 to €5 per client per month, plus a one-time €150. [Coachway](https://coachway.io/pricing/) charges €69 for 5 clients, then €9 per extra client. For 10 clients, a German trainer pays these companies about €110 a month. €29 was a quarter of that.
2. **Giving clients Pro is not a differentiator.** [Hevy Coach gives every client Hevy Pro](https://hevycoach.com/pricing/), and [TrueCoach is free for clients](https://help.truecoach.co/en/articles/2403968-cost-to-clients). Every competitor's client app is free. So I've removed the "Includes Pro worth €41.70" anchor.
3. **The useful comparison is training and nutrition together.** Trainerize sells nutrition as an [add-on: $20/month up to Pro 15, $45 from Pro 30](https://www.trainerize.com/pricing/). With nutrition added, Trainerize is about €61 for 15 clients and €108 for 30.
4. **Trainers can afford it.** Online coaching in Germany [costs a client €80 to €250 a month](https://coachway.io/de/was-kostet-online-coaching/). Ten clients bring a trainer €800 to €2,500 a month, so €49 is 2% to 6% of that revenue.

You were right: €29 sat with Hevy Coach, which has no nutrition, and below every product that does both.

## 1. Pricing model

Banded per-seat pricing with a free tier for trainers, and freemium flat pricing for trainees, because that is what `LicencePlanCatalog` and the paywall already do. Nutrilize's pure per-client model is the alternative. It is fairer to small rosters, but it bills a different amount every month and would mean rewriting the seat logic. I'd skip lifetime plans, because sync, chat and attachments keep costing money.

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

### Trainees (unchanged from the first pass)

Pro goes to **€6.99/month** and stays at **€49.99/year**, which is 40% off and the same price as [YAZIO](https://www.giga.de/artikel/yazio-welche-kosten-gibt-es-was-gibt-es-kostenlos/). Free keeps 1 plan, 3 meal templates, 10 custom foods and 90 days of history.

## 3. Competitive pricing context

Checked 2026-10-05. The vendor pages are blocked from this session, so each price comes from a search of the vendor's own domain where possible (Trainerize, TrueCoach, Everfit, Hevy Coach, Nutrilize, Coachway) and from third-party pages otherwise. Check each one on the vendor's site before you publish.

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

The Nutrilize estimates are per-client prices times client count. Its page gives €9 per client at 20 clients and €5 at the top band.

Where ForgeForm sits:

- **Solo at €49:** below the US training-and-nutrition bundles (€52 to €61) and well below the German ones (€110 to €114). It is only above the training-only tools (Hevy Coach, Kahunas).
- **Pro at €99:** below Trainerize with nutrition (€108), and above PT Distinction and Hevy Coach, both of which cover 50 clients for about €78.
- **Studio at €199:** **the weakest price.** Coaches with 100 clients can buy unlimited-client plans at €86 to €91 (Kahunas, My PT Hub), and those include payments or a branded app, which ForgeForm doesn't have. €199 is defensible only against Trainerize with nutrition (€235). If Studio trainers resist, drop it to €179 before you touch Solo or Pro.

**Features competitors have and ForgeForm doesn't:** billing the trainer's own clients, a branded app, an exercise video library, check-in forms and automations. These are why I'd stay under Nutrilize and Coachway rather than match them. **What ForgeForm has that they don't:** a German-language app built on the BLS food database, EU hosting, end-to-end encrypted chat, and a tracker the client keeps using after the coaching ends.

## 4. Unit economics

Fees: [Stripe EEA cards 1.5% + €0.25](https://support.stripe.com/questions/pricing-updates-for-businesses-based-in-the-european-economic-area-(eea)), [Stripe Billing 0.7%](https://erpresearch.com/erp-add-ons/billing-subscriptions/stripe-billing/pricing).

| Tier | Price | Card fee | Billing fee | You keep / mo |
|---|---|---|---|---|
| Solo | €49 | €0.99 | €0.34 | **€47.67** |
| Pro | €99 | €1.74 | €0.69 | **€96.57** |
| Studio | €199 | €3.24 | €1.39 | **€194.37** |

Estimate: each coached client costs €0.10 to €0.30 a month to run, more than a solo trainee because of chat sockets kept open on Cloud Run and attachments stored in R2. A full Studio roster is therefore €10 to €30 a month, and gross margin stays above 80% on every tier. Check this against `[Cloud Run + database bill] ÷ [active coached clients]`.

Break-even: at an estimated €50 a month in fixed costs, **one Solo trainer covers it.** A Pro-tier trainer brings in €96.57 a month, as much as 32 trainees on annual Pro, and puts 30 people in the app.

## 5. Pricing psychology

- **Anchor on the trainer's revenue, not the client app.** "€49 a month: less than one client's monthly fee." Every competitor gives the client app away, so it can't be the anchor.
- **Pro is the target tier.** It gives 3x Solo's seats for 2x the price, at €3.30 a seat instead of €4.90. Mark it "Most coaches".
- **Annual is "2 months free"**, the same framing [TrueCoach](https://help.truecoach.co/en/articles/3483326-billing-frequency) and Everfit (16%) use. On each tier card, show the price as "€41/mo, billed yearly". `licence_screen.dart` still shows no price at all, so a trainer first sees it at Stripe Checkout. Fix that first.

## 6. Launch vs. scale

- **Founding-coach offer:** 40% off for 12 months for the first 25 paying trainers, which puts Solo at €29, Pro at €59 and Studio at €119. Your first-pass prices become the launch discount instead of the list price. Set it up as a Stripe coupon so `TierForPrice` still maps every subscription.
- **Trial:** keep 14 days with a card required, because that blocks the loophole. Hevy Coach, PT Distinction and My PT Hub give 30 days without a card. If trial starts are low, extend to 30 days but keep the card.
- **Grandfathering:** founding coaches get 60 days' notice before the year ends, then move to list price. A coach who joins at list price keeps that price for 12 months after any increase.
- **When to raise or restructure:**
  1. Trial-to-paid above 40% across 30 trials: raise Solo to €59.
  2. More than 30% of Free trainers stall at 3 clients: add a 5-seat tier at €25. A 4-client trainer paying €49 is the cliff to watch. Trainerize Pro 5 with nutrition costs about €39.
  3. Studio converts under half as often as Pro: drop Studio to €179.
  4. Once you build billing for trainers' clients or a branded app, move toward the Nutrilize and Coachway range (Solo €79 or more).

## This week

1. Create the three Stripe prices plus annual prices and the founding coupon, then fill `STRIPE_PRICE_*`.
2. Show the price on each `_TierRow`, read from Stripe, since prices stay out of code.
3. Change the €4.89 per-seat rule in `docs/trainer-licensing.md` to a €1.50 floor. Solo already sits at €4.90 a seat; the rule only matters for Pro and Studio.
4. Set Play monthly to €6.99 for new subscribers.

Next: `/founder:competitor-matrix` to build out the German competitor set (Nutrilize, Coachway), and `/founder:landing-page` for the coach pricing page.
