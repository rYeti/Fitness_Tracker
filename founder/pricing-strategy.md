<!-- /pricing-strategy · 2026-10-13 · input: (empty; product, payer and pricing idea read from docs/trainer-licensing.md and docs/paywall-free-trial.md) -->

# ForgeForm Trainer Console pricing

Assumption: the product being priced is the trainer licence (Free 3, Solo 10, Pro 30, Studio 100 seats), paid by trainers through Stripe. Consumer Pro stays as it is.
Assumption: the market is the EU, mainly German-speaking, priced in EUR, shown excluding VAT because buyers are businesses.
Assumption: seat counts stay as built (`LicencePlanCatalog`), so this designs prices for three paid tiers above Free.
Assumption: consumer Pro is €4.89 a month including VAT (from `docs/trainer-licensing.md`).

## Your current idea, and where it's wrong

`docs/trainer-licensing.md` says the per-seat price should stay near €4.89, so that ten people can't pool on one licence for cheap Pro. That is right for Solo and wrong for the two bigger tiers. At €4.89 a seat, Studio would cost at least €489 a month. That's three times Hevy Coach's 100-client bracket ($160), which also gives every client its Pro app free. Nobody pools 100 strangers to save under €3 each while handing over their logs. So guard against pooling where it's plausible (10 friends) and price to the market where it isn't.

## 1. Pricing model analysis

| Model | Fit score | Pros | Cons |
|-------|-----------|------|------|
| Flat subscription | 2 | Simple | Each client costs you a gifted Pro, and a flat price ignores that |
| Usage-based | 1 | Tracks load | Trainers can't predict the bill; usage is not where the value is |
| Per-seat, in bands | 5 | Matches the value (clients coached) and the cost (Pro gifted per client); already built | Moving up a band is a jump in price |
| Freemium | 4 | Free 3 seats lets a trainer invite their first clients without a card | Free users cost hosting |
| Credits | 1 | None for this product | Trainers think in clients, not credits |
| One-time purchase | 1 | None | Recurring hosting and gifted Pro need recurring revenue |

**Recommendation: per-seat in bands, with Free as the entry.** It's already built, and it answers the trainer's question ("how many clients can I coach?") in one number.

## 2. Tier design

Annual price = 10 months, which is a 17% discount.

**Free: €0, 3 clients**
- Console, chat, workout builder, programme library, check-ins, nutrition targets
- 3 seats (active clients plus open invites)
- No Pro for the trainer or the clients
- Upgrade trigger: the 4th client, or wanting clients to get Pro

**Solo: €39/mo, €390/yr (€3.90 per seat)**
- 10 clients
- ForgeForm Pro for the trainer and every client (€48.90 a month at the consumer price)
- Body measurements, progress photos and exercise demo videos for clients
- Weekly check-ins with figures filled in automatically
- 14-day trial, card required
- Upgrade trigger: the 11th client

**Pro: €89/mo, €890/yr (€2.97 per seat). This is the target tier.**
- 30 clients
- Everything in Solo
- Programme library assigned to many clients at once
- Upgrade trigger: the 31st client, or a second coach joining

**Studio: €199/mo, €1,990/yr (€1.99 per seat)**
- 100 clients
- Everything in Pro
- Self-serve through the Stripe portal
- Upgrade trigger: over 100 clients, handled by talking to the buyer

Solo at €3.90 a seat leaves a pooling group saving €0.99 a person a month against consumer Pro. Nobody organises that.

## 3. Competitive pricing context

Checked 2026-10-13. The official pricing pages could not be reached from this environment, so these figures come from third-party pages updated in 2026. The sources disagree in places. Confirm on each vendor's site before publishing.

| Competitor | Price (USD/mo) | Included | ForgeForm sits | Because |
|---|---|---|---|---|
| [Hevy Coach](https://coachway.io/articles/hevy-coach-review) | $25 (10 clients), $50 (25), $90 (50), $160 (100) | Clients get Hevy Pro free. No nutrition, no client billing | Above at 10, level at 30, above at 100 | ForgeForm includes nutrition targets, check-ins and measurements, which Hevy Coach lacks |
| [TrueCoach](https://www.quickcoach.fit/truecoach-pricing-2026.html) | $29.98 (5), $69.98 (20), $164.98 (50) | Workouts, messaging. 14-day trial, no card | Below per client at every band | TrueCoach is the premium anchor, and undercutting it is easy to explain |
| [Trainerize](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives) | Free (1), $9 to $10 (2), $23 to $25 (5) up to $250 (200), Studio Plus $248 | Advanced nutrition is a $20 to $45 add-on | Below once add-ons are counted | Nutrition is included in ForgeForm, an add-on there |
| [Everfit](https://www.quickcoach.fit/everfit-pricing-2026.html) | Free (5), $19 (5), about $77 (50, annual) | Automation is a $29 add-on | Above | Everfit is the price floor. Don't chase it, because its free tier is bigger than any price you can match |

Sell the Pro gift on every plan card: "Your clients get ForgeForm Pro, worth €4.89 each." Hevy Coach is the only listed competitor that does the same, and it has no nutrition.

## 4. Unit economics check

**Cost per active user per month**
- Hosting: Estimate €0.20. Arithmetic: a €50 monthly bill for Cloud Run and Postgres, shared by 250 active users. Replace it with your real bill.
- Storage for photos and attachments: Estimate under €0.01 (0.5 GB per user at about €0.015 per GB).
- Support: Estimate €0. You're the founder, so support is your time.
- Stripe fee: Estimate 1.5% + €0.25 per charge (EEA card rate; confirm on Stripe's pricing page).

| Tier | Price | Stripe | Hosting (trainer + clients) | Gross margin |
|---|---|---|---|---|
| Solo | €39 | €0.84 | 11 × €0.20 = €2.20 | 92% |
| Pro | €89 | €1.59 | 31 × €0.20 = €6.20 | 91% |
| Studio | €199 | €3.24 | 101 × €0.20 = €20.20 | 88% |

**The real cost is the Pro you no longer sell.** A consumer paying €4.89 including VAT nets you €3.49. Arithmetic: €4.89 / 1.19 German VAT = €4.11, minus a 15% store commission (estimate: the small-business rate on both stores). A Solo seat nets about €3.80 after Stripe, so it beats a lost consumer sale. A Pro or Studio seat nets less, and that only matters for clients who would have bought Pro themselves. Most coached clients would not have bought Pro on their own, so that loss is small (estimate).

**Break-even:** Estimate €60/mo of fixed cost (the €50 hosting floor plus about €10 of store developer fees). One Pro customer or two Solo customers cover it. To pay yourself, divide `[your monthly income target]` by the €70 blended ARPU below.

**Target blended ARPU: €70 per paying trainer.** Estimate, assuming 60% Solo, 30% Pro and 10% Studio: 0.6 × 39 + 0.3 × 89 + 0.1 × 199 = €70.

## 5. Pricing psychology

- **Anchoring:** put Studio first on the plan screen. €199 makes €89 look moderate, because people judge a price against the first one they see. On every card, show the gifted Pro beside the price ("10 × Pro included, worth €48.90"). It anchors on a number you set yourself.
- **Decoy:** Solo is the decoy for Pro. For €50 more, the trainer gets 20 more clients and the price per client falls from €3.90 to €2.97. Print the per-client price under each tier so the drop is visible.
- **Annual framing:** say "2 months free", not "17% off", and show the monthly equivalent (Pro: €74.17/mo, billed €890 a year). People value a whole free period more than a percentage, and the smaller monthly figure is what they compare.

## 6. Launch pricing vs. scale pricing

- **Launch price (first 90 days):** a 25% founding discount on the same prices (Solo €29.25, Pro €66.75, Studio €149.25), kept for as long as the subscription runs. It buys early feedback and first testimonials while the product has no reviews.
- **Do it with a Stripe coupon, not new prices.** `LicencePlanCatalog.TierForPrice` maps exactly one price id per tier. If founding customers sat on separate price ids, their webhooks would match no tier, and the code deliberately leaves the tier unchanged in that case. Upgrades and renewals from those trainers would then stop updating their licence. A "forever" coupon on the standard price ids needs no code change.
- **Grandfathering:** founding customers keep the coupon while subscribed; cancelling loses it. If you ever change the price ids, map the old ones too first.
- **Price increases:** raise prices for new customers only, the first time any of these happens:
  - trial-to-paid conversion stays above 40% for two months in a row, which means you're underpriced (estimate threshold)
  - 25 paying trainers, which gives you enough testimonials to stop discounting
  - you ship a feature that a listed competitor sells as an add-on, such as client payments or automations

  Announce the increase 30 days ahead, by email and in the console.

- **Keep the 14-day trial card-required,** even though TrueCoach, Hevy Coach and My PT Hub don't ask for a card. A trial gifts Pro to the clients, so a cardless trial reopens the loophole `docs/trainer-licensing.md` closes. Free with 3 clients is the no-card way in.
