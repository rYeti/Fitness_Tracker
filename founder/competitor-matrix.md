<!-- /competitor-matrix · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Competitor matrix: ForgeForm (trainers and solo users)

**Sources:** prices come from comparison sites and app-store trackers, checked 2026-10-21, not from the vendors' own pricing pages. Verify each one before using it in public. Funding is Not found unless linked.

## Part A: Trainer Console

### Landscape

| Competitor | Reported pricing | Pitch |
|---|---|---|
| ABC Trainerize | Free 1 client; Pro from about $23 to 25 for 5 clients, scaling; add-ons: payments $10, branded app $169 one-time, nutrition $20 to 45 ([FitBudd](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives)) | All-in-one with payments |
| TrueCoach | about $30 for 5, $70 for 20, $165 for 50 ([QuickCoach](https://www.quickcoach.fit/truecoach-pricing-2026.html)) | Simple workout delivery |
| Everfit | Free to 5; Pro from about $19 for 5; add-ons: meal plans $39, automation $29 ([QuickCoach](https://www.quickcoach.fit/everfit-pricing-2026.html)) | Coaching with automation |
| Hevy Coach | $25 for 1 to 10, $50 for 11 to 25, $90 for 26 to 50; no nutrition, client billing or branded app ([Coachway](https://coachway.io/articles/hevy-coach-review)) | Coaching on a lifting tracker |
| My PT Hub | about $25 for 3; about $59 unlimited ([G2](https://www.g2.com/products/my-pt-hub/pricing)) | Business app for PTs |

ForgeForm today: Free 3 · Solo 59 for 10 · Pro 119 for 30 · Studio 239 for 200 (100 in code). `founder/pricing-strategy.md` recommends Solo 49 and Studio 100.

### Feature matrix (Unknown means not sourced this session)

| Feature | ForgeForm | Trainerize | TrueCoach | Everfit | Hevy Coach | My PT Hub |
|---|---|---|---|---|---|---|
| Programme library, assign copies | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |
| Logged sets with RPE for the coach | Yes | Unknown | Unknown | Unknown | Yes | Unknown |
| Nutrition targets plus visible diary | Yes, included | Paid add-on | Unknown | Paid add-on | No | Unknown |
| Check-in pre-filled from logs | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |
| Trainer's own check-in questions | Yes (new) | Unknown | Unknown | Unknown | Unknown | Unknown |
| Invite by link | Yes (new) | Yes (per `docs/trainer-invite-links.md`, not sourced here) | Unknown | Yes (same) | Unknown | Unknown |
| E2E encrypted chat | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |
| Client billing | No | Paid add-on | Partial (fees) | Unknown | No | Unknown |
| Branded app | No | Paid add-on | Unknown | Unknown | No | Paid add-on |
| Automation and habits | No | Unknown | Unknown | Paid add-on | Unknown | Unknown |
| iPhone app | **No; web app in Safari, broken today (W1)** | Unknown | Unknown | Unknown | Yes (Hevy is on iOS) | Unknown |
| German UI and GDPR posture | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |

## Part B: The app for solo users

### Landscape

| App | Covers | Reported price | Free tier (reported) |
|---|---|---|---|
| YAZIO (yazio.com) | Nutrition | about 30 to 50 EUR a year, varies by promotion ([Giga](https://www.giga.de/artikel/yazio-welche-kosten-gibt-es-was-gibt-es-kostenlos/), [Nutrola](https://nutrola.app/en/blog/why-is-yazio-so-expensive-now)) | Basic diary; about 2M weekly active users in Germany, Q2 2025 ([Sensor Tower](https://sensortower.com/blog/2025-q2-unified-top-5-health%20and%20fitness-revenue-de-600af518241bc16eb8dce802)) |
| FDDB (fddb.info) | Nutrition, German food database | Premium 39.99 EUR a year list, often 12 to 18 EUR on promotion ([mydealz](https://www.mydealz.de/deals/1-jahr-fddb-premium-fur-1499eur-statt-3999eur-2737890)) | Unknown |
| MyFitnessPal | Nutrition | Premium $19.99 a month or $79.99 a year; Premium+ $99.99 a year ([Recurdash](https://recurdash.com/subscription-pricing/myfitnesspal)) | Ads; barcode scanning is Premium only |
| Hevy | Training | Pro $2.99 a month, $23.99 a year, $74.99 lifetime ([SensAI](https://www.sensai.fit/blog/fitness-app-pricing-free-tier-comparison)) | 4 routines, 7 custom exercises (reported) |
| Strong | Training | PRO $4.99 a month, $29.99 a year, $99.99 lifetime ([SensAI](https://www.sensai.fit/blog/strong-app-review-2026)) | Unlimited workouts, 3 templates |
| MacroFactor | Nutrition plus a workouts app | $71.99 a year per app; $89.99 a year for both ([MacroFactor help](https://help.macrofactorapp.com/en/articles/393-how-macrofactor-subscriptions-and-bundles-work)) | Unknown |

ForgeForm Pro: 4.89 EUR a month, 49.99 EUR a year, 2-week trial.

### Feature matrix

| Feature | ForgeForm | YAZIO | FDDB | MyFitnessPal | Hevy | Strong | MacroFactor |
|---|---|---|---|---|---|---|---|
| Food diary | Free | Yes | Yes | Yes | No | No | Yes |
| Barcode scanning on the free tier | Yes | Unknown | Unknown | **No** | n/a | n/a | Unknown |
| Workout logging | Free | Unknown | No | Partial | Yes | Yes | Separate app |
| Training and nutrition in one app | Yes | Unknown | No | Partial | No | No | Two apps, one bundle |
| Adaptive calorie estimate | Pro | Unknown | Unknown | Unknown | No | No | Yes |
| Vitamins and minerals | Pro | Unknown | Unknown | Unknown | No | No | Unknown |
| Personal bests | Pro | No | No | No | Yes | Yes | Unknown |
| German interface | Yes | Yes | Yes | Unknown | Unknown | Unknown | Unknown |
| Verified German food database | **Yes: BLS 4.0, 7,140 foods (checked in browser)** | Unknown | Yes (its core pitch) | Unknown | n/a | n/a | Unknown |
| No ads | Yes | Unknown | Unknown | No (free tier) | Unknown | Unknown | Unknown |
| iPhone app | **No; web app in Safari, broken today (W1)** | Yes | Unknown | Yes | Yes | Yes | Yes |
| Coach can join later in the same app | Yes | No | No | No | Yes (Hevy Coach) | No | No |

## What ForgeForm is still missing

| # | Gap | Sides | Notes |
|---|---|---|---|
| 1 | **A working iPhone route** | Both | Every solo competitor above is on iOS. Since November an iPhone user is sent to the web app (Safari, Add to Home Screen), and the invite link opens it. But since 23 November the web app can't store its own database, so a new user's first plan fails and a client's history never appears (W1 in `founder/feature-check.md`). Fixing W1 restores the stopgap; a real iOS app is still the gap |
| 2 | **Public store presence** | App | Releases still go to the Play internal track. The English and German listing text is written (in the repo). No ratings or reviews yet |
| 3 | **Health Connect, Apple Health and wearables** | Both | Nothing in the code. Solo users expect steps and calories burned |
| 4 | **Client billing** | Console | Rivals sell it as an add-on |
| 5 | **Pro in the web app** | App | Built but switched off: a RevenueCat web checkout waits on legal items (withdrawal function, German order button, processor list in the privacy policy; `docs/web-pro-billing.md` §6). The web now recognises Pro bought on Android, and says where to buy instead of "No plans available" |
| 6 | **Lifetime purchase option** | App | Hevy and Strong offer one; some lifters prefer it |
| 7 | **The web app losing its data (W1)** | Both | October's two trust defects (D1 sync, D2 invented weights) are fixed and verified. The rerun's new one is bigger: every write in the browser fails once the bundled databases are loaded |
| 8 | **Launch basics** | Both | Mostly done: website and console hosted on `forgeform.de`, Impressum, terms, withdrawal notice and a cancellation button published. Still open: a lawyer's review of the terms, and email still goes out through the Gmail API |

## Positioning gaps

1. **Training and nutrition in one app, one German subscription.**
   - Today a lifter pays for Hevy ($23.99) plus YAZIO (about 30 to 50 EUR). MacroFactor's bundle is $89.99.
   - ForgeForm's 49.99 EUR covers both. Difficulty for rivals: high, because each would need the other half built.
   - Head start: 12 months or more, estimate.
2. **The coach path inside the same app.**
   - A solo user can join a trainer and keep all their history; the trainer gets a console built on it.
   - Only Hevy has a coaching product, and it has no nutrition.
   - Head start: 12 months, estimate.
3. **Check-ins pre-filled from logs** (console). Head start about 6 months, estimate.

## Threat ranking

1. **Hevy and Hevy Coach: high.**
   - Cheapest training app, on iOS, with a coaching product already.
   - If it adds nutrition, it covers both of ForgeForm's audiences.
   - Release speed not checked.
2. **YAZIO: high on the solo side.**
   - German, with millions of users and promotions that undercut 49.99.
   - It doesn't do training (Unknown, verify), so it threatens the nutrition half only.
3. **Everfit: medium on the console side.** Free to 5 clients, with add-ons that cover ForgeForm's features.

## Recommendations

- **Position to own:** "One app for training and nutrition, in German, with the German government's food database built in, and your coach in the same app when you want one." Lead the console pitch with check-ins, and the app pitch with the bundle.
- **Ship first:** the W1 fix from `founder/feature-check.md`, because the web app is now the iPhone route for both audiences. Then a public Play listing, then iOS. Health Connect comes next for solo users, and client billing for trainers.
- **Watch:** Hevy. It has iOS, a cheap Pro and a coaching product. Nutrition is all it lacks to meet ForgeForm head-on.
