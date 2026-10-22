<!-- /pricing-strategy · 2026-10-22 · input: rerun after a Playwright feature check of both clients (founder/feature-check.md) -->

# Pricing strategy: ForgeForm

There are two price lists, and they constrain each other.

| | Today |
|---|---|
| Solo users | Free, or Pro at 4.89 EUR a month or 49.99 EUR a year, with a 2-week trial on the annual plan (`docs/paywall-free-trial.md`, `docs/trainer-licensing.md`). Confirm both prices in the Play Console. |
| Trainers (your idea, may change) | Free 3 clients · Solo 10 at 59 · Pro 30 at 119 · Studio 200 at 239. Every paid plan includes Pro for the trainer and every client. |

**What the browser check found** (`founder/feature-check.md`):
- **Web:** solo Pro can't be bought in the web app ("No plans available"), and Pro bought on Android isn't recognised there (D5). Every solo euro goes through the Play Store until iOS or web billing exists.
- **Revenue leak:** Free-choice mode, sold on the paywall, can be switched on without Pro from the plan editor (D3). Close it before launch, or take it off the paywall list.

**The constraint between them** (`docs/trainer-licensing.md`): a trainer seat must not be a cheaper way to buy Pro than the store. Otherwise a group of friends buys a trainer plan instead ("bulk-discount pooling").

## 1. Pricing model analysis

| Model | Solo app | Console | Notes |
|---|---|---|---|
| Flat subscription | 4 | 2 | Solo: the category norm. Console: ignores roster size |
| Usage-based | 1 | 1 | No natural unit |
| Per-seat (banded) | n/a | 5 | Every coaching rival does it |
| Freemium | 5 | 4 | Solo users need to log for weeks before they see value |
| Credits | 1 | 1 | Confusing |
| One-time (lifetime) | 3 | 1 | Hevy and Strong offer it. It hurts recurring revenue |

**Recommendation:**
- Solo app: freemium plus a flat subscription.
- Console: freemium plus seat bands.

Both are what you already have. The changes below are the numbers.

## 2. Tier design

### Solo app

| | Free | Pro monthly | Pro annual |
|---|---|---|---|
| Price | 0 | **6.99** (was 4.89) | **49.99** (unchanged), shown as 4.17 a month, 40% off |
| Trial | n/a | none | 2 weeks |
| Food diary, barcode scan, targets | Yes | Yes | Yes |
| Workout logging, 873 exercises | Yes | Yes | Yes |
| Own workout plans | 1, up to 12 weeks | Unlimited, up to 52 weeks | Same |
| Meal templates | 3 | Unlimited | Same |
| Progress history | 90 days | All-time and custom | Same |
| Personal bests, correlation chart, adaptive calories, vitamins and minerals, body measurements | No | Yes | Same |
| Progress photos, no ads | Yes | Yes | Yes |

**Why the monthly price goes up:**
- At 4.89 a month the annual plan saves only 15% (58.68 against 49.99), so few people choose it, and the annual plan is where the trial and retention are.
- At 6.99 the annual plan saves 40%, about the size of Hevy's discount (33%) and Strong's (50%) ([SensAI](https://www.sensai.fit/blog/fitness-app-pricing-free-tier-comparison), [SensAI review](https://www.sensai.fit/blog/strong-app-review-2026)).

**Upgrade triggers:**
- the first time a chart would show day 91;
- a second plan;
- a fourth meal template.

The 90-day limit is the honest one: the user's own history is what they're paying to keep seeing.

### Console

| | Free | Solo | Pro | Studio |
|---|---|---|---|---|
| Monthly | 0 | **49** (was 59) | 119 | 239 |
| Annual per month (2 months free) | 0 | 41 | 99 | 199 |
| Clients | 3 | 10 | 30 | **100** (was 200) |
| Per seat per month | n/a | 4.90 | 3.97 | 2.39 |
| Pro for trainer and every client | No | Yes | Yes | Yes |

**Why these numbers:**
- A trainer seat at 4.90 or less costs more per person than solo Pro annual (4.17 a month), but must be bought monthly by one person for ten. Pooling no longer pays.
- Studio at 200 seats for 239 would be 1.20 a seat. Anyone could buy it to hand out Pro. 100 seats is also what the code grants.
- Solo at 49 closes most of the gap to Hevy Coach ($25 for 10, [Coachway](https://coachway.io/articles/hevy-coach-review)).

## 3. Competitive context (reported prices, checked 2026-10-21)

**Solo app (Pro annual 49.99 EUR, training and nutrition together):**

| App | Reported price | ForgeForm sits |
|---|---|---|
| Hevy Pro | $23.99 a year, training only ([SensAI](https://www.sensai.fit/blog/fitness-app-pricing-free-tier-comparison)) | Above; it adds nutrition |
| Strong PRO | $29.99 a year, training only ([SensAI](https://www.sensai.fit/blog/strong-app-review-2026)) | Above; same reason |
| YAZIO PRO | about 30 to 50 EUR a year, nutrition only, often discounted ([Giga](https://www.giga.de/artikel/yazio-welche-kosten-gibt-es-was-gibt-es-kostenlos/)) | Same or above; it adds training |
| FDDB Premium | 39.99 EUR a year list, nutrition ([mydealz](https://www.mydealz.de/deals/1-jahr-fddb-premium-fur-1499eur-statt-3999eur-2737890)) | Above |
| MyFitnessPal Premium | $79.99 a year, nutrition ([Recurdash](https://recurdash.com/subscription-pricing/myfitnesspal)) | Below, and the barcode scan is free |
| MacroFactor bundle | $89.99 a year, both ([MacroFactor](https://help.macrofactorapp.com/en/articles/393-how-macrofactor-subscriptions-and-bundles-work)) | Well below |

The message: **"Hevy plus YAZIO in one app, for less than both."**

**Console:** see `founder/competitor-matrix.md` Part A. Solo at 49 sits:
- above Hevy Coach, but with nutrition included;
- between TrueCoach's tiers;
- level with Trainerize or Everfit once their nutrition add-ons are counted.

## 4. Unit economics (estimates)

**Solo Pro annual, 49.99 EUR:**

| Step | Amount |
|---|---|
| Price including German VAT | 49.99 |
| Less 19% VAT | 42.01 |
| Less store commission (15% for subscriptions on Google Play: general knowledge, Not sourced here) | 35.71 net a year |
| Per month | about 2.98 |
| Hosting per active user (sync, photos) | estimate 0.05 EUR a month |
| Gross margin | about 98% |

- RevenueCat is free below a revenue threshold. Its current terms were not checked.

**Console Solo, 49 EUR a month:**
- Less Stripe fees: estimate 1.5% + 0.25 = about 1.00 EUR.
- Storage: about 0.50 EUR.
- Gross margin: about 97%.
- VAT handling depends on Stripe Tax, which is not configured yet.

**Fixed infrastructure** (Cloud Run Frankfurt, Postgres, storage, email): estimate 60 EUR a month. Check the actual bill.

**Break-even on infrastructure:** 2 Solo trainers, or 20 annual Pro subscribers.

**Break-even on a 3,000 EUR monthly founder salary (assumption):**
- about 39 trainers at an 80 EUR blended margin;
- or about 1,030 annual Pro subscribers (3,060 / 2.98);
- or a mix.

The trainer side gets there with 25 times fewer customers. That is why it leads.

## 5. Pricing psychology

- **Anchor (solo):** show monthly 6.99 first, struck against annual "4.17 a month, billed 49.99 a year, 40% off". The trial is attached to annual.
- **Anchor (console):** highlight Pro (119 for 30) in the middle. Studio at 239 is the decoy that makes Pro look sensible.
- **Framing:** solo, "less than Hevy plus YAZIO". Console, "your clients get Pro included (worth 49.99 a year each)".
- **PAngV (German price rules):** always show the full price, with VAT and the billing period. The paywall already does this since #144.

## 6. Launch pricing vs. scale pricing

- **Launch:**
  - Solo: keep 49.99 a year and add a launch offer of 34.99 for the first year, for the first 1,000 subscribers (store promo or intro price).
  - Console: founding trainers get Solo at 29 a month for 12 months, as a Stripe coupon, never a code change.
- **Grandfathering:** launch prices hold for as long as the subscription runs. Store intro prices end after the intro period by design; say so on the paywall.
- **Raise prices when:**
  - solo annual: iOS and Health Connect ship, and month-12 renewal is above 40%;
  - console: 30 paying trainers on Solo with monthly churn under 5% for 3 months.
  - Give 30 days' notice by email for console plans. App-store increases follow each store's own consent rules.
