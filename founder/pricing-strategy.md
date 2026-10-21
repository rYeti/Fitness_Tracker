<!-- /pricing-strategy · 2026-10-21 · input: run every founder skill for ForgeForm; context from founder/ and the repo docs -->

# Pricing strategy: ForgeForm Trainer Console

Your current idea (`founder/facts.md`, may change): Free 3 clients, Solo 10 at 59, Pro 30 at 119, Studio 200 at 239. All paid plans include ForgeForm Pro for the trainer and every client.
Assumption: euros per month, VAT shown as Stripe Tax decides (Stripe Tax is still to be configured).
Constraint from `docs/trainer-licensing.md`: the effective price per seat should stay near the 4.89 EUR consumer Pro price. Below it, a group of friends can buy a trainer plan to get Pro cheaper than the app store sells it ("bulk-discount pooling").

## 1. Pricing model analysis

| Model | Fit (1 to 5) | Pros | Cons |
|---|---|---|---|
| Flat subscription | 2 | Simple | A 5-client PT and a 50-client coach pay the same |
| Usage-based | 1 | Fair | "Usage" for coaching is clients, which is per-seat anyway |
| Per-seat (banded) | 5 | Matches how coaches think ("I have 18 clients"); every rival does it | Bands create cliffs |
| Freemium | 4 | Free 3 clients lets a PT try with real clients | Free users cost support time |
| Credits | 1 | None for this product | Confusing to coaches |
| One-time purchase | 1 | None | No recurring revenue; Pro for clients is a running cost |

**Recommendation: freemium plus seat bands, as you have.** Every competitor in `founder/competitor-matrix.md` prices by client count. Coaches compare per client, so fight on that axis.

## 2. Tier design (recommended changes in bold)

| | Free | **Solo** | Pro | Studio |
|---|---|---|---|---|
| Monthly | 0 | **49** (was 59) | 119 | 239 |
| Annual (per month, 2 months free, 17% off) | 0 | **41** | **99** | **199** |
| Clients | 3 | 10 | 30 | **100** (was 200) |
| Per seat | n/a | 4.90 | 3.97 | 2.39 |
| Console, programmes, check-ins, nutrition targets, chat | Yes | Yes | Yes | Yes |
| Pro for trainer and every client | No | Yes | Yes | Yes |
| Demo videos, progress photos, measurements | Yes | Yes | Yes | Yes |
| Self-serve | Yes | Yes | Yes | Yes |

**Why Solo goes to 49:**
- 49 for 10 is 4.90 a seat, exactly at the consumer price, so pooling is not cheaper than the store.
- It closes most of the gap to the rivals Jana compares against: Hevy Coach $25 for 10 and TrueCoach about $70 for 20 ([Coachway](https://coachway.io/articles/hevy-coach-review), [QuickCoach](https://www.quickcoach.fit/truecoach-pricing-2026.html)).
- At 59 you are the most expensive small plan on the list, and Jana is the primary persona.

**Why Studio stays at 100 seats:**
- 239 for 200 is 1.20 a seat, a quarter of the consumer price. Anyone can buy it to give 200 people Pro.
- The code already says 100 (`LicencePlanCatalog`), so this also ends the mismatch with your price list.
- If a real 200-client coach appears, sell them a custom plan by hand.

**Upgrade triggers:**
- Free to Solo: the 4th client. Their invite is refused until the trainer upgrades.
- Solo to Pro: the 11th client.
- Pro to Studio: the 31st client.

Over the limit blocks new invites and never removes a client.

## 3. Competitive context (reported prices, checked 2026-10-21 via comparison sites)

| Competitor | Reported price | ForgeForm Solo 49 sits |
|---|---|---|
| Hevy Coach | $25 for 1 to 10, $50 for 11 to 25 ([Coachway](https://coachway.io/articles/hevy-coach-review)) | Above. Justified by nutrition and check-ins, which Hevy Coach lacks |
| TrueCoach | about $30 for 5, $70 for 20 ([QuickCoach](https://www.quickcoach.fit/truecoach-pricing-2026.html)) | Between |
| Everfit | free to 5, Pro from about $19, scaling ([QuickCoach](https://www.quickcoach.fit/everfit-pricing-2026.html)) | Above at the low end. Everfit charges add-ons for meal plans ($39) and automation ($29) |
| Trainerize | Pro from about $23 to 25 for 5, plus nutrition add-on $20 to 45 ([FitBudd](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives)) | Similar once the nutrition add-on is counted |
| My PT Hub | about $59 unlimited ([G2](https://www.g2.com/products/my-pt-hub/pricing)) | Same price, fewer seats; win on German and check-ins |

The position: **"Everything included, no add-ons, and your clients get Pro."** That holds only if you verify each rival's add-ons on their own pages before saying it publicly.

## 4. Unit economics (all estimates)

Fixed infrastructure (Cloud Run in Frankfurt, Postgres, object storage, domain, email provider):
- Estimate: 60 EUR a month at low volume.
- Not confirmed against your bills: check the Google Cloud invoice.

Variable cost per trainer:
- Storage and egress for photos, videos and attachments: estimate 0.50 EUR a month for a 10-client trainer.
- Stripe card fee (EEA cards, from general knowledge, Not sourced here): estimate 1.5% + 0.25 EUR.
  - 49 × 1.5% + 0.25 = about 1.00 EUR.
- Support time: not counted.

| Tier | Price | Variable cost | Gross margin |
|---|---|---|---|
| Solo | 49 | about 1.50 | about 97% |
| Pro | 119 | about 3.60 | about 97% |
| Studio | 239 | about 7.00 | about 97% |

- Break-even on fixed infrastructure: 60 / 47.50 = 2 Solo trainers.
- Break-even on a modest founder salary of 3,000 EUR a month (assumption): 3,060 / 80 blended margin = about 39 paying trainers.
- Target blended ARPU: 80 EUR a month. Estimate: 60% Solo, 30% Pro, 10% Studio = 29.40 + 35.70 + 23.90 = 89.

The real cost is store-free Pro for clients: you give away a product you sell for 4.89. That costs no cash, but it caps how low the per-seat price can go.

## 5. Pricing psychology

- **Anchor:** show Pro (119, 30 clients) in the middle and highlighted. Most hybrid PTs grow past 10 clients in January.
- **Decoy:** Studio at 239 makes Pro look like the sensible choice for anyone above 10.
- **Annual framing:** show "2 months free" and the monthly equivalent (41 instead of 49) next to the yearly price. PAngV requires the full price and the billing period to be visible.

## 6. Launch pricing vs. scale pricing

- **Launch (first 90 days):** founding trainers (campaign brief) get Solo at 29 a month for 12 months, given as a Stripe coupon, never a code change. It rewards them for testing and giving quotes.
- **Grandfathering:** founding and launch customers keep their price for as long as they stay subscribed. Say so in writing at signup.
- **Price increases:**
  - Raise Solo to 59 when 30 paying trainers are on Solo and monthly churn is under 5% for 3 months.
  - Raise all tiers when iOS and client billing ship, because each removes a reason to stay with a rival.
  - Give 30 days' notice by email.
