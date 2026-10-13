<!-- /pricing-strategy · 2026-10-13 · input: (empty; rerun to cover non-trainer users as well as trainers, per founder/facts.md) -->

# ForgeForm pricing: both customer groups

This replaces the trainer-only version from earlier today. Your input changes two saved facts:
- The trainer per-seat rule of "near €4.89" now applies only to Solo (see below).
- Non-trainers are in scope.

Assumption: consumer Pro is live at €4.89/mo and €49.99/yr including VAT. The docs also show €34.99 as an annual price (`docs/paywall-free-trial.md`), so check which one the stores actually charge.
Assumption: the consumer trial is 14 days, set in the stores.
Assumption: trainer prices are shown excluding VAT, because trainers buy as businesses. Consumer prices include VAT.

## Where the current pricing is wrong

1. **The consumer annual plan is only 15% off monthly** (€49.99 against 12 × €4.89 = €58.68).
   - Health & Fitness is the one category where annual plans are most of the sales, at 60.6% ([Adapty 2026](https://adapty.io/state-of-in-app-subscriptions/)).
   - Hevy discounts annual by 33% ($23.99 against 12 × $2.99) and MyFitnessPal by 67% ($79.99 against 12 × $19.99), per `founder/competitor-matrix.md`.
   - A weak discount pushes people to monthly, which churns faster.
2. **The trainer per-seat rule only holds for Solo.** At €4.89 a seat, Studio would cost at least €489 against Hevy Coach's $160 for 100 clients. That's unchanged from the earlier version.

## 1. Pricing model analysis

| Model | Non-trainers | Trainers | Pros | Cons |
|---|---|---|---|---|
| Flat subscription | 5 | 2 | One price for logging, the same as Hevy and YAZIO | For trainers, it ignores the Pro each client receives |
| Usage-based | 1 | 1 | Tracks load | Nobody wants a meter on their workout log |
| Per-seat, in bands | 1 | 5 | Matches clients coached and the Pro gifted to each; already built | A jump at each band |
| Freemium | 5 | 4 | Logging stays free, so the trainer's clients and future customers start without paying | Free users cost hosting |
| Credits | 1 | 1 | None here | Confusing for both groups |
| One-time purchase | 2 | 1 | Hevy sells $74.99 lifetime | Sync and storage cost money every month |

**Recommendation: freemium plus a flat subscription for non-trainers, and per-seat bands for trainers.** One price can't fit both groups, because a non-trainer buys features for one person and a trainer buys capacity for many. Both models are already built (RevenueCat and Stripe), so this is a price change in the dashboards, not code.

## 2. Tier design

**Free (non-trainers and coached clients): €0**
- Unlimited workout and meal logging, with sync across devices
- Progress photos
- Up to 10 custom foods
- Limited workout plans and meal templates
- Recent history only
- Upgrade trigger: the 11th custom food, a second plan, or wanting all-time history and personal bests

**ForgeForm Pro (non-trainers): €4.89/mo or €39.99/yr (32% off)**
- All-time history, custom date ranges, and personal bests for every exercise
- Unlimited workout plans, plans up to 1 year, and free-choice scheduling
- Unlimited meal templates and custom foods
- Vitamins and minerals breakdown
- Weight and calorie correlation chart
- Body measurements, and CSV export
- Upgrade trigger: a person starts coaching others. Any trainer feature needs a separate trainer account.

**Trainer licences (excluding VAT, annual = 10 months, 17% off)**

| | Free | Solo | Pro (target) | Studio |
|---|---|---|---|---|
| Clients | 3 | 10 | 30 | 100 |
| Monthly | €0 | €39 | €89 | €199 |
| Annual | €0 | €390 | €890 | €1,990 |
| Per client | n/a | €3.90 | €2.97 | €1.99 |
| Pro for trainer and clients | No | Yes | Yes | Yes |
| Upgrade trigger | 4th client | 11th client | 31st client | over 100: talk to them |

Every trainer tier includes the console, chat, the builder, the programme library, check-ins and nutrition targets. Studio is self-serve through the Stripe portal.

**How the two ladders interact:** consumer annual Pro works out at €3.33/mo including VAT. A Solo seat costs €4.64 including VAT, and a Pro seat €3.53. So pooling on a fake trainer licence costs more than buying Pro yourself at every tier except Studio. Studio saves under €1 a person, and only if 100 strangers share all their logs with one "trainer". That makes the lower annual price safer, not riskier.

## 3. Competitive pricing context

All from `founder/competitor-matrix.md`, checked 2026-10-13 through third-party pages.

| Competitor | Price | Included | ForgeForm sits | Because |
|---|---|---|---|---|
| [Hevy Pro](https://www.sensai.fit/blog/hevy-review-2026) | $2.99/mo, $23.99/yr, $74.99 lifetime | Strength logging only | Above | ForgeForm adds nutrition, which Hevy doesn't have |
| [YAZIO Pro](https://www.mydealz.de/deals/yazio-premium-fur-767eur-uber-vpn-turkei-2710415) | €29.99/yr (third-party) | Food logging and fasting, no strength logging | Above by €10 | One app replaces two |
| [MyFitnessPal Premium](https://subger.com/en/gb/service/myfitnesspal) | $19.99/mo, $79.99/yr (unverified) | Food logging, macros | Below | It's the premium consumer anchor, and the comparison favours ForgeForm |
| [Hevy Coach](https://coachway.io/articles/hevy-coach-review) | $25 (10 clients) to $160 (100) | Clients get Hevy Pro free, no nutrition | Above at 10, level at 30 | ForgeForm adds nutrition targets and check-ins |
| [TrueCoach](https://www.quickcoach.fit/truecoach-pricing-2026.html) | $29.98 (5), $69.98 (20), $164.98 (50) | Programming, messaging | Below per client | It's the premium trainer anchor |

## 4. Unit economics check

**Costs** (all estimates):
- Hosting: €0.20 per active user per month. Arithmetic: a €50 monthly Cloud Run and Postgres bill shared by 250 users. Replace it with your real bill.
- Store commission: 15% (the small-business rate on both stores).
- Stripe: 1.5% + €0.25 per charge.
- RevenueCat: free up to $2,500 monthly tracked revenue, then 1% ([Dodo Payments, 2026](https://dodopayments.com/blogs/revenuecat-alternatives/)).

| Plan | Net revenue per month | Cost | Gross margin |
|---|---|---|---|
| Consumer monthly | €4.89 / 1.19 VAT × 0.85 = €3.49 | €0.20 | 94% |
| Consumer annual | €39.99 / 1.19 × 0.85 / 12 = €2.38 | €0.20 | 92% |
| Trainer Solo | €39 − €0.84 Stripe = €38.16 | 11 × €0.20 = €2.20 | 92% |
| Trainer Pro | €89 − €1.59 = €87.41 | 31 × €0.20 = €6.20 | 91% |
| Trainer Studio | €199 − €3.24 = €195.76 | 101 × €0.20 = €20.20 | 88% |

Free users cost €0.20 each and pay nothing. At a 5% free-to-paid rate (estimate), each consumer subscriber carries 19 free users. With their own hosting, that's €4.00 a month, more than either consumer plan nets (€2.38 or €3.49). **Trainers pay for the free tier.** If consumer conversion stays below 5%, cut the free history window rather than raising Pro's price.

**Break-even** on an estimated €60/mo of fixed cost: 19 monthly or 28 annual consumer subscribers (counting only their own hosting), or 2 Solo trainers, or 1 Pro trainer.

**Target blended ARPU (estimate):**
- Paying trainer: €70 (60% Solo, 30% Pro, 10% Studio).
- Paying consumer: €2.80 net per month (60% annual, as the Adapty Health & Fitness figure suggests).

## 5. Pricing psychology

- **Anchoring:** on the consumer paywall, show "Hevy Pro and YAZIO Pro together: about €52 a year" above €39.99. One app costs less than the two it replaces. The €52 is an estimate converting $23.99 at about €0.92; confirm Hevy's euro price in the store. For trainers, list Studio first, and show "10 × Pro included, worth €48.90" on Solo.
- **Decoy:** the monthly consumer plan is the decoy. €4.89/mo beside "€3.33/mo, billed €39.99 yearly" makes annual the obvious choice, which is the plan that retains. For trainers, Solo does the same job for Pro by printing the per-client drop from €3.90 to €2.97.
- **Annual framing:** say "nearly 4 months free" for consumers and "2 months free" for trainers. Never use a percentage. The paywall already pre-selects annual with the trial (`_defaultPackage`), so the trial lands on the plan you want.

## 6. Launch pricing vs. scale pricing

**Launch price, first 90 days**
- **Consumers:** a store introductory offer of €29.99 for the first year, then €39.99. That matches YAZIO for a German user switching, and both stores renew at the full price automatically.
- **Trainers:** a 25% "forever" Stripe coupon on the normal price ids. Not new prices, because `LicencePlanCatalog.TierForPrice` maps exactly one price id per tier, and a second id would stop updating those licences.

**Grandfathering**
- **Consumers:** when you raise prices, choose the store option that keeps existing subscribers at their current price. Confirm how it works in each console.
- **Trainers:** keep the coupon while subscribed. Cancelling loses it.

**Price increases**
- **Consumers:** raise annual to €44.99 for new subscribers once trial-to-paid stays above 35%, the Health & Fitness level in Adapty's 2026 report, for two months in a row.
- **Trainers:** raise when any of these happens first:
  - trial-to-paid stays above 40% for two months (estimate)
  - 25 paying trainers
  - you ship something a competitor sells as an add-on, such as client payments or automations
- Announce every increase 30 days ahead.

**Trials:** keep the trainer trial card-required, because it gives clients Pro. The consumer trial needs no change; the stores already take a payment method.
