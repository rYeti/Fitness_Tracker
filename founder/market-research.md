<!-- /market-research · 2026-12-17 · decisions: (a) trainer plan pricing, (b) Trainer Console positioning, (c) consumer Pro pricing, (d) go/no-go on a market · geography: DACH first -->

# Market research: DACH trainer software and consumer Pro

Researched 2026-12-17. Every competitor price below comes from **third-party sources** (review blogs, comparison sites and software directories, several of them run by competitors). This session could not open any vendor's own pricing page because its network allowlist doesn't include those sites. Check the vendor pages before you quote a competitor's price anywhere public.

## 1. Executive answer

| Decision | Answer | Confidence |
|---|---|---|
| **(a) Trainer plan pricing** | Keep the ladder's shape, but fix two things first. The Studio seat count was **100 in the code and 200 on the website**. At 200 seats Studio works out to **€1.20 a client**, a quarter of the €4.89 consumer Pro price, which is the pooling loophole `docs/trainer-licensing.md` warns about. **Decided 2026-12-17: Studio is 100 clients** (€2.39 a client), so the website changed, not the code. Solo at €59 for 10 clients costs more than the cheapest tools (Hevy Coach $25 for 10, Everfit free up to 5). It is roughly in line with Trainerize once Trainerize's nutrition add-on is counted. So price is not where Solo wins. It has to win on what's included. | Medium on the competitor figures, high on the two internal problems |
| **(b) Positioning** | Lead with **solo and hybrid personal trainers in DACH who coach 5–30 clients and care about nutrition**. Lead with three things the US tools don't offer together: German throughout, health data hosted in Frankfurt, and nutrition plus the client's own Pro included, with no add-ons. Don't lead with Studio yet: the studios' software category is booking, payments and memberships, which ForgeForm doesn't do. | Medium |
| **(c) Consumer Pro €4.89/month** | Leave it as it is. It's half MyFitnessPal Premium's monthly price (€9.99) and below Yazio PRO's list price (€6.99). It's above the workout-only Hevy Pro (about $2.99–3.99). The annual price is €34.99 (€2.92 a month, 40% off paying monthly): below MyFitnessPal's €49.99 and Yazio's €83.90 list price, about level with Yazio's €35.90 offer, and above the workout-only Hevy ($23.99) and Strong (~$29.99). For one app covering workouts and nutrition, it costs less than Hevy plus Yazio's offer. Most trainees will get Pro through a trainer anyway, so this price matters mostly as the anchor for the trainer seat price. | Medium |
| **(d) Go/no-go on DACH** | **Go, but as a small, reachable niche, not a large market.** Germany has roughly 8,000–10,000 personal trainers (an association estimate), on top of 12.36 million gym members. A plausible paying base is in the low thousands of trainers, which is a few € million a year at most. That justifies a focused launch and real customer conversations. It doesn't justify paid acquisition at scale. | Low on the size estimate, medium on the direction |

The biggest gap: **there are no trainers or testers yet** (`founder/facts.md`), so nothing here measures willingness to pay. Every pricing call above holds only until about eight real DACH trainers have reacted to the actual price page (§4).

## 2. Sources and method

**Method.** Internal evidence first (the repo's licensing doc, website, seat catalogue and deploy region). Then web searches in English and German for competitor prices, DACH market size, consumer app prices, data-protection expectations and public reviews. Where sources disagreed, the figure most sources agree on is used and the disagreement is noted. Prices are monthly-billed list prices unless stated. US prices are in USD and are not converted to euros. They usually exclude sales tax and VAT.

**Not reached:** the official pricing pages of Trainerize, TrueCoach, Everfit, Hevy Coach, Coachway and New Prime (blocked by the session's network), Reddit and other forum threads (none came back in search), and the full DSSV and EuropeActive reports (only press summaries).

| # | Source | Type | Date | Used for |
|---|---|---|---|---|
| I1 | `docs/trainer-licensing.md`, `LicencePlanCatalog.cs` | Internal | current | Tiers, seats (Studio = 100), €4.89 anchor |
| I2 | `website/index.html` §pricing, `founder/landing-page.md` | Internal | 2026-10-16 | Public prices €0/59/119/239; Studio "Up to 200 clients" |
| I3 | `.github/workflows/deploy.yml` | Internal | current | API region `europe-west3` (Frankfurt) |
| S1 | [Uscreen](https://www.uscreen.tv/blog/trainerize-pricing/), [Kahunas](https://kahunas.io/blog/trainerize-pricing), [HubFit](https://hubfit.com/blog/trainerize-pricing), [Trainera](https://trainera.fit/blogs/trainerize-pricing) | Third-party/competitor blogs | 2026 | Trainerize tiers and add-ons |
| S2 | [Fitsly](https://www.fitsly.com/blog/truecoach-pricing), [Onyx](https://onyxcoach.com/en/truecoach-pricing/), [Trainera](https://trainera.fit/blogs/truecoach-pricing) | Third-party | 2026 | TrueCoach tiers |
| S3 | [Kahunas](https://kahunas.io/blog/everfit-pricing), [Coachway](https://coachway.io/articles/everfit-pricing/), [Onyx](https://onyxcoach.com/en/everfit-pricing/) | Third-party/competitor | 2026 | Everfit tiers and add-ons |
| S4 | [Capterra](https://www.capterra.com/p/10015732/Hevy-Coach/pricing/), [GetApp](https://www.getapp.com/personal-trainer-software/a/hevy-coach), [Toolradar](https://toolradar.com/tools/hevy-coach/pricing) | Directories | June–Nov 2026 | Hevy Coach tiers |
| S5 | [Coachway pricing roundup](https://coachway.io/articles/coaching-software-pricing/), [Coachway Zenfit alternatives](https://coachway.io/articles/zenfit-alternatives/) | Competitor blog | 2026 | Coachway and Zenfit prices |
| S6 | [appointmed](https://www.appointmed.com/praxissoftware-fuer-personal-trainer), [New Prime](https://newprime.studio/), [StudioHero](https://studiohero.cloud/software/personal-training/), [TrainerDesk](https://trainerdesk.app/), [FitSuite](https://fitsuite.co/de/confronto/), [CoachZ](https://coachz.de/), [Virtuagym DE](https://business.virtuagym.com/de/blog/beste-ern%C3%A4hrungs-app/) | Vendor sites (via search summaries) | 2026 | German competitors, DSGVO claims |
| S7 | [Coachway Lenus alternatives](https://coachway.io/articles/lenus-alternatives/), [G2 Lenus](https://www.g2.com/products/lenus-ehealth/pricing) | Competitor blog, directory | 2026 | Lenus has no public price, revenue-share model |
| S8 | [DSSV Eckdaten](https://www.dssv.de/deutsche-fitnesswirtschaft/), [DSSV press release 2026](https://www.dssv.de/wp-content/uploads/2026/03/03_18_pm_eckdaten.pdf), [FIBO](https://www.fibo.com/germany/de-de/uber-uns/blog/pressemitteilungen/eckdatenstudie-2025.html) | Trade association | Mar 2025 / Mar 2026 | German gym members and studios |
| S9 | [Bundesverband Personal Training FAQ](https://www.bundesverband-pt.de/faq-items/wie-viele-aktive-personal-fitness-trainer-gibt-es-derzeit-in-deutschland/), [Listflix](https://listflix.de/dienstleistung/personaltrainer/), [Wikipedia DE](https://de.wikipedia.org/wiki/Personal_Training), [edelhelfer 2015](https://www.edelhelfer.com/en/expertise/publications/2015/edelhelfer-personal-training-the-market-in-germany-edition-2015) | Association, database, encyclopedia, old survey | various | Number of German personal trainers |
| S10 | [ATFW](https://www.atfw.ca/blog-3/europeactive-deloitte), [HFB May 2026](https://www.healthandfitnessbusiness.org/may2026/global-voices-europeactive-report) | Summaries of EuropeActive/Deloitte | 2026 | European market (75.5M members) |
| S11 | [BodyPal (MFP DE)](https://bodypalapp.com/de/myfitnesspal-pricing.html), [Macroful (Yazio)](https://www.macroful.app/de/blog/yazio-kosten), [Nutrola (Yazio)](https://nutrola.app/de/blog/how-much-does-yazio-cost-now-2026) | Competitor blogs with App Store snapshots | Sept–Oct 2026 | Consumer nutrition app prices in Germany |
| S12 | [Sensai](https://www.sensai.fit/blog/hevy-review-2026), [Notchlift](https://notchlift.app/blog/is-hevy-free/) | Third-party | 2026 | Hevy Pro prices (USD) |
| S13 | [Trustpilot Trainerize](https://www.trustpilot.com/review/trainerize.com), [Metodo-X](https://metodo-x.com/en/guides/trainerize-reviews), [Promealplan](https://www.promealplan.com/en/blog/trainerize-review-2026) | Public reviews, review roundups | 2026 | What coaches say about Trainerize |
| S14 | [Coachway: what online coaching costs in DE](https://coachway.io/de/was-kostet-online-coaching/) | Competitor blog | 2026 | What German clients pay for online coaching |
| S15 | [WKO](https://www.wko.at/dsgvo4kmu/datenschutz-gesundheitsdaten), [IT-Recht Kanzlei](https://www.it-recht-kanzlei.de/app-datenschutzerklaerung-update-fuer-ki-und-gesundheitsdaten.html) | Chamber of commerce, law firm | 2026 | Art. 9 GDPR consent and third-country transfers |

## 3. Findings

### 3.1 ForgeForm's own offer (internal, observed)

| Plan | Clients (website) | Clients (code) | €/month | € per client when full |
|---|---|---|---|---|
| Free | 3 | 3 | 0 | 0 |
| Solo | 10 | 10 | 59 | 5.90 |
| Pro | 30 | 30 | 119 | 3.97 |
| Studio | **200** | **100** | 239 | **1.20** (200) or 2.39 (100) |

Two problems, both observed:

1. **The website promises a Studio trainer 200 clients, but the API stops them at 100.** A trainer who buys Studio for its advertised capacity hits the limit halfway there. **Decided 2026-12-17: Studio is 100**, so the page changes and the code stays.
2. **Studio's price per client undercuts the pooling guard.** `docs/trainer-licensing.md` says the effective price per client "should stay near the €4.89 consumer Pro price", because every seat gives away Pro. At 200 seats, €1.20 per client means a group of friends would pay a quarter of retail for Pro by sharing one "studio". Pro (€3.97) is near enough. Studio is not.

What every paid plan includes that competitors charge extra for, or don't offer: nutrition targets with macro and micronutrient tracking, the client's own Pro (€4.89 a month retail each), the auto-filled weekly check-in, progress photos, body measurements, end-to-end encrypted chat, and an API hosted in **Frankfurt** (`europe-west3`). What it doesn't have: client payments, booking or scheduling, and a branded app.

The site doesn't say whether the trainer prices are **net or gross**. The plans are sold to businesses only (`docs/legal-compliance-eu-de.md` §20). Most German B2B competitors state their prices net ("zzgl. MwSt." or "netto"). Check the wording against the legal doc before changing it.

**Checked in Stripe (live account, 2026-12-17).** Solo, Pro and Studio are monthly prices of €59, €119 and €239, the same as on the website. There are no annual trainer prices. No subscriptions and no tax registrations exist yet, so Stripe Tax computes nothing, which fits the Kleinunternehmer status. Two things are out of date. The Studio product's description says "Trainer Console für bis zu 100 Kunden", which became correct once Studio was settled at 100. And the customer portal linked neither the terms nor the privacy policy. It now links `forgeform.de/de/agb` and `/de/datenschutz` (set 2026-12-17).

### 3.2 Competitors: price at the roster sizes that matter

Monthly-billed list prices from third-party sources (S1–S6). Each cell shows the price of the smallest plan that covers that roster size, before add-ons.

| Tool | Origin | 5 clients | 10 | 20 | 30 | 50 | 100 | Common paid add-ons |
|---|---|---|---|---|---|---|---|---|
| **ForgeForm** | DE | €59 (Free covers 3) | €59 | €119 | €119 | €239 | €239 | none |
| Trainerize | US/CA (ABC) | $25 | $50 (15) | $79 (30) | $79 | $135 | $225 | Advanced nutrition $20–45, Stripe payments $10, branded app $169 one-off |
| TrueCoach | US | $29.98 | $69.98 (20) | $69.98 | $164.98 (50) | $164.98 | quote | sources conflict on a 5% payments fee |
| Everfit | US/VN | free | $49 (20) | $49 | $95 (50) | $95 | ~$290 (300) | Meal plans $39, payments $9, automation from $29 |
| Hevy Coach | ES/US | $25 | $25 | $50 (25) | $90 (50) | $90 | $160 | none reported |
| Coachway | EU | $39 (or €69) | +$4.99 (or €9) per extra client | | | | | sources conflict on currency and base |
| Zenfit | DK | €106 (10) | €106 | €306 | €20 per client above 20 | | | 3.6% payment fee |
| Lenus | DK | no public price; revenue share in a signed agreement (S7) | | | | | | |
| New Prime / StudioHero / appointmed / TrainerDesk / FitSuite | DE/AT | from €49 net / €39 / €45 net / €39.99 incl. VAT / €50 | | | | | | mostly booking and studio-management tools |

What the table shows (inference):

- **At 10 clients ForgeForm is at the top of the range** for a training-only coach: about 2× Hevy Coach, and above Trainerize Pro 15 before add-ons.
- **At 10–30 clients with nutrition**, Trainerize with Advanced Nutrition ($79 + $20–45 at 30 clients) and Everfit with meal plans ($95 + $39 at 50) sit close to ForgeForm Pro's €119. That puts ForgeForm level on price, and ahead once the clients' own Pro is counted.
- **The German competitors are mostly booking, invoicing and studio-management tools**, not coaching apps. The German coaching apps that are closest (CoachZ, FitSuite, Coachway) sell on EU hosting and DSGVO, which is ForgeForm's ground too.
- **No competitor bundles a consumer subscription for the client.** That's ForgeForm's clearest structural difference, and the "Is it worth it?" line on the site already argues it.

### 3.3 Audience and market size

| Figure | Value | Source and date | Label |
|---|---|---|---|
| Gym members, Germany | 12.36 million (+5.6%) | DSSV, as of 31.12.2025 (S8) | Reported |
| Fitness and health facilities, Germany | 9,647 | DSSV press release, Mar 2026 (S8) | Reported |
| Net revenue, German gyms | €6.25 billion | DSSV, Mar 2026 (S8) | Reported (one summary says €7.6 billion, unresolved) |
| Gym members, Europe | 75.5 million, €39.1 billion revenue | EuropeActive/Deloitte 2026, via summaries (S10) | Reported, secondary |
| Personal trainers, Germany | ~8,000–10,000 full and part time | Bundesverband Personal Training (S9), undated | Estimate by an association |
| Personal-training businesses, Germany | 6,184 | Listflix, 10.10.2026 (S9) | Count of businesses with a public presence |
| Full-time personal trainers, Germany | "about 300 full time, several thousand part time" | Wikipedia DE (S9) | Unsourced claim; conflicts with the association |
| What German clients pay for online coaching | €80–250 a month, specialists €300+ | Coachway, 2026 (S14) | Competitor's claim |
| Austria, Switzerland | no national figures found | — | Gap |

**Estimate: paying DACH base (inference, shown so you can change the inputs).**
Germany has 6,000–10,000 trainers (S9). Assume 25–50% coach clients between sessions with an app at all, and that ForgeForm could win 5–15% of those within a few years. That gives **75–750 paying German trainers**. At an average of €59–119 a month, that's about **€53k–1.07 million a year**, before Austria and Switzerland (perhaps +20–30% by population) and before online-only coaches, who aren't counted anywhere. **The adoption and share rates are assumptions, not sourced.** Treat the range as an order of magnitude, not a forecast.

Why the trainer's client price matters: someone paying €80–250 a month for coaching barely notices €5.90 of software per client, so trainers can absorb or pass on ForgeForm's price. Whether a trainer *values* the included nutrition and the client's own Pro is unmeasured.

### 3.4 Consumer Pro (trainee side)

| App | Scope | Monthly | Annual | Source |
|---|---|---|---|---|
| **ForgeForm Pro** | workouts + nutrition | €4.89 | €34.99 (€2.92/month) | I1; both confirmed by the owner as the store prices, 2026-12-17 |
| MyFitnessPal Premium (DE) | nutrition | €9.99 | €49.99 (higher tiers €21.99 / €87.99) | App Store snapshot 18.10.2026, via S11 |
| Yazio PRO (DE) | nutrition | €6.99 nominal | €83.90 list; €35.90 and €23.90 offers seen | App Store check Oct 2026, via S11 |
| Hevy Pro | workouts | $2.99–3.99 | $23.99; lifetime $74.99 | US App Store, via S12 |
| Strong Pro | workouts | — | ~$29.99 (second-hand) | S12 |

Yazio and MyFitnessPal show discounted annual offers far more often than their list prices. The figure that matters in a German app store is the **annual offer price**. ForgeForm's €34.99 a year is below MyFitnessPal's €49.99 and roughly level with Yazio's common €35.90 offer, though Yazio's €23.90 offer undercuts it. Measured against the annual price, the trainer seat anchor is €2.92 a month per client, not €4.89. Studio's €1.20 is still well below it, while the Pro tier's €3.97 is now above it.

**Free meal templates (checked 2026-12-17).** MyFitnessPal's free tier creates foods, meals and recipes with no limit. It charges for the barcode scanner (Premium) and the meal planner (Premium+), according to its support pages. Lose It reportedly allows 10 saved recipes (from a competitor's blog, unverified). No limit was found for Cronometer, and Yazio's split is undocumented. ForgeForm's 3 was the strictest found, so it is now **10**. Pro is still needed for a larger meal library, but a newcomer switching from MyFitnessPal doesn't hit the limit in their first week.

### 3.5 What coaches say (public reviews, de-identified)

These quotes come through search summaries of public review pages. Check each against the page before you reuse it.

- On Trainerize (Trustpilot): *"App is buggy, requires quite a few additional purchase add-ons and makes it expensive to scale your business."* (S13)
- On Trainerize (Trustpilot): *"really hard to contact support, finding information to cancel is difficult"* (S13)
- A reviewer's objection, paraphrased by a review roundup: crossing a client threshold triggers an automatic price increase the coach didn't choose (S13). That's the same tier-jump problem one source describes for TrueCoach between 20 and 21 clients (S2).
- Ratings snapshot: Trainerize scores 4.7/5 on G2 from 171 reviews and 3.1/5 on Trustpilot from 103 (an aggregator, S13). Coaches seem to like the product and dislike the billing.

The recurring themes: **add-ons stacking up, price jumps at tier boundaries, and cancellation friction.** ForgeForm answers the first (no add-ons), shares the second (Solo→Pro doubles the price at 11 clients), and already answers the third in law (§312k cancellation button, `docs/legal-compliance-eu-de.md` §20).

German-language data-protection expectations: health data falls under Art. 9 GDPR and normally needs explicit consent. Transfers to US vendors need Art. 44+ safeguards (S15). German comparison sites mark the US tools' DSGVO status as "check individually" (S6). That's an opening for ForgeForm, because Frankfurt hosting and API-enforced consent are already built.

## 4. Confidence, gaps and next steps

**Confidence labels.** Internal facts (§3.1): high. Competitor prices: medium. Several sources agree, but none is the vendor's own page, and sources disagree on annual vs monthly billing and on the top tiers. German market size: medium for gym members, low for trainer counts (no official statistic). The paying-base estimate: low (assumed rates). Customer language: low (few sources, one platform, read through summaries).

**Gaps.**
1. Vendor pricing pages, unread (network). Hosts to allow, if you want them read: `www.trainerize.com`, `truecoach.co`, `everfit.io`, `hevycoach.com`, `coachway.io`, `newprime.studio`.
2. No willingness-to-pay evidence from any DACH trainer.
3. No forum or community language (Reddit, German Facebook or Telegram trainer groups). Search returned none, and private groups are out of scope without permission.
4. Austrian and Swiss market figures.
5. ~~Whether the €59/119/239 prices are net~~ answered 2026-12-17: they are final prices, because the owner is a Kleinunternehmer (§ 19 UStG, registration still to be done) and charges no VAT. Pro's annual price, €34.99, also came from the owner that day.

**Recommended actions, in order.**
1. ~~Settle the Studio seat count~~ done 2026-12-17: 100 clients at €239, €2.39 a client, near Pro's annual €2.92 a month. The website now says 100, as the code and Stripe do.
2. ~~Say net or gross on the price table~~ done 2026-12-17. Both landing pages say the prices are final and that no VAT is charged under § 19 UStG, which matches the § 19 note on every Stripe invoice (`TrainerLicenceService.InvoiceFooter`, `docs/legal-compliance-eu-de.md` §4 item 2).
3. **Put the comparison on the page, not just the claim:** "nutrition and every client's Pro included, no add-ons, hosted in Frankfurt, in German." These are the three differences §3.2 and §3.5 support.
4. **Talk to 6–8 DACH trainers** with 5–30 clients (`/user-interviews` can write the script). Show them the real price page and ask what they use and pay today. In particular, find out whether the Solo→Pro step at 11 clients (€59→€119) is where they'd stop. The tier jumps competitors get criticised for suggest it is.
5. **Hold off on paid acquisition and the studio segment** until those conversations show that solo trainers pay. Revisit (d) after the first 20 paying trainers.
6. ~~Record ForgeForm Pro's annual price here and compare it against Yazio's and MyFitnessPal's annual offers~~ done 2026-12-17 (§1 c, §3.4).

## 5. Rampify run (2026-12-17)

The same question was run again through Rampify's **Market Opportunity** playbook on the forgeform.de project. Before the run would start, Rampify needed a business profile; it was saved from the draft you approved, plus your note that the trainee app works on its own and is already on Google Play. Four fresh assistants, who knew nothing about ForgeForm, answered one buyer question each, using web search:

| Probe | Question in short | ForgeForm named? | Who was named |
|---|---|---|---|
| Buyer | German PT, 15 clients: which apps, in German and GDPR-compliant? | no | Traindoo, Virtuagym, Coachway, Trainero, Online Coach, Trainerize, Everfit, TrueCoach, Zenfit |
| Skeptic | Why pay €50–120 when MyFitnessPal and WhatsApp are free? | no | Trainerize, Everfit, MyFitnessPal, TrueCoach, Virtuagym, Trainero, QuickCoach |
| Practitioner | 20 online clients: nutrition costs extra, food logged elsewhere, Sundays spent chasing check-ins | no | Trainerize, Everfit, Kahunas, TrueCoach, FitBudd, Assistant Coach |
| Industry watcher | Who else, especially European, German, or apps clients use on their own? | no | Nutrilize, Coachway, Virtuagym, Trainero, Hevy Coach, QuickCoach, Kahunas and 10 more |

**What it adds to §1–4:**
- **Mention rate is 0 of 4.** A search for "ForgeForm" found no matching product. Nobody evaluating tools today will come across it. The sources these answers cite are listing sites (Capterra.de, GetApp.de) and German "beste Apps für Personal Trainer" roundups.
- **The market is crowded and fragmented in DACH.** Trainerize, Everfit and TrueCoach appear everywhere. The German-language field is wider than §3.2 had: Nutrilize (reported at €5–12.50 per client plus €150 onboarding, from a competitor source), Traindoo, Trainero, Fitness Coach Suite and Online Coach also appear.
- **The Practitioner probe described ForgeForm's own fix without knowing it exists.** Its advice was to pre-fill the check-in from what the app already knows and to pick a platform with nutrition included. Its stated pains were food logged in a different app and Sundays spent chasing check-ins.
- **Hevy Coach is the only other "app clients use on their own, plus a coach layer"** that came up. Hevy covers workouts only; ForgeForm covers workouts and nutrition.

**Recommended wedge (Rampify spec, status "idea"):** *one app clients already log workouts and food in, so the weekly check-in arrives filled in: German, hosted in Frankfurt, nutrition included.* German and Frankfurt hosting are the supporting proof, not the lead, because Nutrilize, Traindoo, Trainero and Virtuagym already claim them. Confidence is low: every source behind it is vendor or affiliate content. The spec's validation tasks overlap §4: interview 8 trainers, count invited clients who already had an account, test two headlines, get listed on the sites AI answers cite, run the playbook again in 60 days, and check Nutrilize's and Traindoo's prices.

**Rampify profile update (2026-12-17).** You asked not to focus only on the Trainer Console, so the Rampify product is now "ForgeForm" (category: *workout and nutrition tracker app, with a console for personal trainers*). The goal now counts Pro subscribers training on their own as well as paying trainers. The competitor list holds twelve: the seven coaching tools, plus QuickCoach, Trainero, Virtuagym, Kahunas and MyFitnessPal. The Market Opportunity run above asked trainer questions only. Asking solo-tracker questions (MyFitnessPal, Yazio, Hevy and Strong territory) was the gap that remained; §6 fills it. The profile's description now comes from the whole feature inventory (`founder/app-features.md`): the app on its own, the Trainer Console, the website and the platform under them.

## 6. Rampify run for people training on their own (2026-12-17)

A second Market Opportunity run asked the questions someone tracking on their own would ask. The trainer run in §5 covers the console; the two runs share one Rampify profile built from the whole inventory.

| Probe | Question in short | ForgeForm named? | Who was named |
|---|---|---|---|
| Buyer | Lifting 4×/week, losing 8 kg: one German app for plan, barcode calories and weight, and the price? | no | GYMKY, Athlyx, MCI, Hevy, Yazio, FDDB, MyFitnessPal, MacroFactor Workouts |
| Skeptic | Why one app when Hevy and MyFitnessPal/Yazio are each better at their part? | no | Hevy, MyFitnessPal, Yazio, MacroFactor |
| Practitioner | Strong + Yazio + a notes app; keeps forgetting one; noisy scale; MyFitnessPal wanted €10 | no | Strong, Yazio, MyFitnessPal, Happy Scale, MacroFactor, Cronometer |
| Industry watcher | Smaller, European, offline apps with export that do all three? | no | Train Libre, Hypertrack, CaloriePro, FitForge, Razora, Freeletics, MacroFactor (+ Workouts) |

**What it adds:**
- **Mention rate is 0 of 4 again**, and 19 other apps were named. No app showed up in all four answers; MyFitnessPal and MacroFactor showed up in three. The market is crowded and nobody owns it.
- **The default advice is still two apps.** Hevy or Strong for lifting, plus Yazio, Cronometer or FDDB for food. The skeptic's case for one app is linking the two: training-day calories, strength shown next to protein, a coach who sees both. It warns against apps that just put two unlinked features side by side. For a user without a coach, ForgeForm currently links weight and food through Pro's adaptive calorie target. Separate rest-day targets exist only when a coach sets them.
- **The only German all-in-one named was GYMKY**, at about €19.99/month or €119.99/year on the German App Store. ForgeForm Pro costs €4.89/month or €34.99/year. MyFitnessPal was advised against twice because its barcode scanner has been paid since 2022. ForgeForm's scanner is free.
- **Small apps are visible; ForgeForm isn't.** Train Libre, CaloriePro and Razora were found through a plain page that lists their features (App Store, GitHub Pages, F-Droid). Nothing public described ForgeForm's solo app in any depth: forgeform.de is aimed at trainers, `/de/app` was mostly install instructions, and no answer cited the Play listing. `/de/app` and `/app` have since been rewritten as the solo pages (2026-12-17, `docs/website-landing-page.md` §8). Razora (iPhone, data hosted in Germany, calories and set logging) is the closest match.
- **Prices come from search summaries.** They were not checked in a German store.
- **Rampify's competitor list** now has fifteen entries. MacroFactor, Yazio and Hevy were added after this run (2026-12-17).

**Recommended wedge (Rampify spec, status "idea"):** *one app instead of three for German-speaking lifters on a cut: training plan, free barcode scanner with German foods, weight trend, works offline, CSV/JSON export, hosted in Frankfurt.* The copy angle is "is my cut working?". That was the practitioner's real question, and it's answered by the weight trend plus Pro's adaptive target. The biggest risk is the missing iOS app: on iPhone the web app has no scanner torch, no Pro purchase and no notifications. Confidence is low. Validation tasks: run the four probes again now and 30 and 60 days after a solo page goes live, publish one indexable German page for training on your own, run a Play listing experiment on the German short description, interview five lifters who use two apps (and note iPhone vs Android), and check competitor prices in a German store by hand.
