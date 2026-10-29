<!-- /competitor-matrix · 2026-10-29 · input: ForgeForm, fitness tracker + personal trainer coaching console -->

# ForgeForm: competitor matrix

Assumption: the buyer is an independent personal trainer or online coach in Germany or the wider EU with 3 to 50 clients. `PRODUCT.md` and `founder/facts.md` name trainers as the main audience; the German market is inferred from the app's English and German UI, its BLS food import and the EU legal work in `docs/legal-compliance-eu-de.md`.

Assumption: every competitor price below comes from third-party pricing write-ups found on 2026-10-29. The vendors' own pricing pages could not be fetched from this session (their domains are blocked by its network settings), so check each one before quoting it publicly. Many of those write-ups are published by rival coaching apps, which have a reason to make competitors look expensive.

## 1. Market landscape

| Competitor | Founded and funding | Pricing (checked 2026-10-29) | Segment | Differentiator |
|---|---|---|---|---|
| **ABC Trainerize** (trainerize.com) | Vancouver. Acquired by ABC Financial (a Thoma Bravo portfolio company) in Sept 2020, price not disclosed ([BetaKit](https://betakit.com/?p=289021), [Thoma Bravo](https://www.thomabravo.com/press-releases/abc-financial-acquires-trainerize-accelerating-a-mobile-first-total-fitness-experience-for-workouts-personal-training-nutrition-and-lifestyle-coaching)) | Free for 1 client, Grow $10/mo for 2, Pro 5 $25/mo, up to Pro 200 at $250/mo, Studio Plus $275 for 500 clients. Nutrition, payments and video are paid add-ons ([HubFit](https://hubfit.com/blog/trainerize-pricing), [Uscreen](https://www.uscreen.tv/blog/trainerize-pricing/)) | SMB, gyms | Training, nutrition, habits and billing in one system, with the widest list of wearables |
| **TrueCoach** (truecoach.co) | Boulder. $2M round in July 2019 ([BizWest](https://bizwest.com/2019/07/19/boulder-fitness-tech-firm-raises-2m/)). Acquired by Transaction Services Group (Advent International) in April 2020 ([Coverager](https://coverager.com/truecoach-raises-2m/), [MergerLinks](https://app.mergerlinks.com/transactions/2020-04-27-truecoach/service-providers)) | Starter $29.98/mo for 5 clients, Standard $69.98 for 20, Pro $164.98 for 50, custom above that. 14-day trial, no free tier ([Trainera](https://trainera.fit/blogs/truecoach-pricing), [Onyx](https://onyxcoach.com/en/truecoach-pricing/)) | Prosumer, SMB | Simple programming tool that clients find easy |
| **Everfit** (everfit.io) | San Francisco. About $0.9M convertible note in Oct 2019, no later round found ([CB Insights](https://www.cbinsights.com/company/everfit/financials)) | Free for 5 clients. Pro from about $19/mo for 5, up to about $290 for 300. Studio from about $105 for 50. Add-ons: Autoflow $29, Payments $9, Meal Plans $39 ([Coachway](https://coachway.io/articles/everfit-pricing/), [QuickCoach](https://www.quickcoach.fit/everfit-pricing-2026.html)) | Prosumer, SMB | Generous free tier, automation and broad wearable sync |
| **Hevy Coach** (hevycoach.com) | Spain. The consumer app Hevy is bootstrapped, per its founders in 2023 ([RevenueCat](https://www.revenuecat.com/blog/growth/guillem-ros-hevy-podcast), [Ottawa Business Journal](https://obj.ca/fitness-app-entrepreneur-pumped-by-hevys-progress-to-2m-in-annual-revenue/)). One directory claims $4M in seed funding; unverified ([StartupHub](https://www.startuphub.ai/startups/hevy)) | $25/mo for up to 10 clients, $50 for 11 to 25, $90 for 26 to 50, $160 for 51 to 100, $250 for 101 to 200. 30-day trial without a card, monthly only, and clients get Hevy Pro free ([Trainera](https://trainera.fit/blogs/hevy-coach-pricing), [Coachway](https://coachway.io/articles/hevy-coach-review/)) | Prosumer | Coaching on top of a workout logger millions already use |
| **Kahunas** (kahunas.io) | UK. Funding: Not found | Essentials $35/mo for 25 clients, Growth $69 for 50, Ultimate $99 unlimited with a branded app. 14-day trial. No commission on client payments ([Coachway](https://coachway.io/articles/kahunas-pricing/), [ProMealPlan](https://www.promealplan.com/en/blog/kahunas-review-2026)) | Online coaches | Check-in focused, flat price for an unlimited roster |
| **My PT Hub** (mypthub.net) | UK. Funding: Not found | Starter €25/mo (3 clients), Premium €59 unlimited, Ultimate €215. Branded app €95 one-off, white label €145/mo. 30-day trial ([Trainera](https://trainera.fit/blogs/my-pt-hub-pricing), [Coachway](https://coachway.io/articles/my-pt-hub-review/)) | SMB, gyms | Unlimited clients on a mid-priced plan, priced in euros |
| **Traindoo** (traindoo.io) | Munich, a TU München spin-off run by nutrilize GmbH ([Traindoo help](https://intercom.help/traindoo/de/articles/6911973-was-ist-traindoo)). Funding: Not found | Not found | DACH coaches | German-language coaching with nutrition, built in Germany |

## 2. Feature comparison matrix

| Feature | ForgeForm | Trainerize | TrueCoach | Everfit | Hevy Coach | Kahunas | My PT Hub |
|---|---|---|---|---|---|---|---|
| Programme library, assign copies | Yes | Yes | Yes | Yes | Yes | Yes | Yes |
| Built-in food logging in the client's own app | Yes (Open Food Facts + BLS, barcode) | Partial (MyFitnessPal sync, add-on) | Unknown | Partial (Meal Plans add-on) | No | Partial | Unknown |
| Separate calorie and macro targets for rest days | Yes | Unknown | Unknown | Unknown | No | Unknown | Unknown |
| Weekly check-in pre-filled from logs | Yes | Partial (forms) | Unknown | Partial ("basic") | Unknown | Partial (forms) | Unknown |
| End-to-end encrypted chat | Yes | Unknown | Unknown | Unknown | Unknown | Unknown | Unknown |
| Progress photos and measurements | Yes | Yes | Unknown | Yes | Unknown | Yes | Unknown |
| Wearable sync (Apple Health, Garmin, etc.) | No | Yes | Yes (Standard+) | Yes | Unknown | Unknown | Unknown |
| Habit tracking | No | Yes | Yes | Unknown | Unknown | Unknown | Unknown |
| Client billing through the platform | No | Yes (add-on) | Yes | Yes (add-on) | No | Yes | Unknown |
| Automated messages and sequences | No | Yes | Unknown | Yes (Autoflow add-on) | Unknown | Unknown | Unknown |
| Branded client app | No | Yes (higher tiers) | Yes (Standard+) | Unknown | No | Yes (Ultimate) | Yes (paid extra) |
| Client gets the premium tracker free | Yes (paid plans) | Unknown | Unknown | Unknown | Yes | Unknown | Unknown |
| Free tier | Yes (3 clients) | Yes (1 client) | No | Yes (5 clients) | No | No | No |

Sources for the competitor cells: [FirstRep](https://firstrep.fit/blog/firstrep-vs-trainerize-vs-everfit), [FitEcho](https://fitecho.ai/blog/truecoach-vs-trainerize-vs-everfit), [Capterra reviews of Trainerize](https://capterra.com/p/140262/Trainerize/reviews/), plus the pricing links above.

## 3. Positioning gaps

**Gap 1: nutrition logged inside the client's own app, with a German food database.** Trainerize leans on MyFitnessPal sync, which reviewers call "an ongoing problem" that support has not fixed ([Capterra, 2025](https://capterra.com/p/140262/Trainerize/reviews/)). Hevy Coach has no nutrition at all. ForgeForm already logs food natively with barcode scanning, Open Food Facts and the BLS (the German national nutrient database), and turns it into rest-day-aware targets the trainer sets. Difficulty: already built. Head start: Estimate 12 to 18 months against Hevy Coach. Its consumer app would need a food database, a logging UX and a target model, which is the scope ForgeForm took several releases to get right.

**Gap 2: GDPR-first coaching for EU trainers.** A German comparison site marks down Trainerize for hosting outside the EU and an English-first UI ([fitprotools.de via search](https://fitprotools.de/personal-trainer-software/)). ForgeForm has German as a first-class language, end-to-end encrypted chat, recorded health-data consent and no third-party requests before consent. Difficulty: low to finish (EU hosting choice, a processing agreement (AVV) template, an Impressum). Head start: Estimate 6 to 12 months. The US platforms have had years to localise and have not, because the EU is not their main market.

**Gap 3: check-ins that arrive already filled in.** Kahunas and Trainerize use forms the client fills in by hand. ForgeForm computes sessions, average calories, days on target and the weight trend from what the client logged. Difficulty: built. Head start: Estimate 6 months. Anyone with native nutrition data could copy it, but only Trainerize has that data, through a sync that reviewers say is unreliable.

## 4. Threat assessment

1. **Hevy Coach: high.** The consumer app counted 1.5 million users in 2023 ([OBJ](https://obj.ca/fitness-app-entrepreneur-pumped-by-hevys-progress-to-2m-in-annual-revenue/)), it charges $25 for 10 clients, and it also gives clients premium free. If it adds nutrition, it overlaps ForgeForm almost entirely and arrives with a far larger user base.
2. **Everfit: medium.** Its free tier (5 clients) beats ForgeForm's (3), and it is the cheapest broad platform. Nutrition, automation and payments are add-ons, so its full price for a 30-client coach lands near ForgeForm's.
3. **Trainerize: medium.** It has the most features and is backed by private equity, but nutrition depends on the MyFitnessPal sync and it is English-first. It is a threat in gyms more than with solo coaches in Germany.

Release speed was not checked: no changelogs could be fetched from this session.

## 5. Strategic recommendations

- **Position to own:** German-speaking independent coaches who coach nutrition as well as training. One app for the client, food logged natively against a German database, check-ins that fill themselves in, GDPR handled.
- **Feature to ship first:** Apple Health and Health Connect sync (steps, sleep, weight from smart scales). It is the one table row where every major competitor says Yes and ForgeForm says No, and wearables topped ACSM's trend survey for 2026 ([Polaris summary](https://www.polarismarketresearch.com/industry-analysis/fitness-app-market)). See `founder/market-analysis.md` for the full list.
- **Competitor to watch:** Hevy Coach. It is one feature (nutrition) away from this exact niche, and it already gives clients free premium on a cheaper price ladder.
