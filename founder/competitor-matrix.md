<!-- /competitor-matrix · 2026-10-21 · input: what my app is still missing vs competitors; read all .md files for context -->

# ForgeForm Trainer Console: competitor matrix

Assumption: the target customer is a solo online coach or small studio trainer in Germany and the EU, with 3 to 50 clients. This comes from `PRODUCT.md` and `founder/landing-page.md`.
Assumption: ForgeForm prices are euros per month (not confirmed by you). Competitor prices are USD.
Source limit: every competitor price below comes from comparison sites, not the vendors' own pricing pages. A web fetch of the vendor pages was not run in this session. Treat each price as "reported", and check it before it goes on a public page. Checked 2026-10-21.

## 1. Landscape

| Competitor | Segment | Reported pricing (source) | Funding | One-line pitch |
|---|---|---|---|---|
| ABC Trainerize (trainerize.com) | PT and gym, from solo to studio | Free 1 client; Grow about $9 to 10 for 2 clients; Pro from about $23 to 25 for 5 clients, scaling by roster; Studio Plus about $248 to 275 per location. Add-ons: Stripe payments $10, branded app $169 one-time, advanced nutrition $20 to 45 ([FitBudd](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives), [QuickCoach](https://www.quickcoach.fit/trainerize-pricing-2026.html)) | Not found | All-in-one training, nutrition and payments app |
| TrueCoach (truecoach.co) | Online and in-person coaches | Starter 5 clients about $30; Standard 20 clients about $70; Pro 50 clients about $165; custom above 50 ([QuickCoach](https://www.quickcoach.fit/truecoach-pricing-2026.html)). Older listings show $19, $49, $99, so prices moved. | Not found | Simple workout delivery for coaches |
| Everfit (everfit.io) | Online coaches, studios | Starter free to 5 clients; Pro from about $19 for 5 clients, about $77 for 50; Studio from about $105 for 50. Add-ons: Autoflow $29, meal plans $39 ([QuickCoach](https://www.quickcoach.fit/everfit-pricing-2026.html), [Exercise.com](https://www.exercise.com/grow/how-much-does-everfit-cost)) | Not found | Coaching platform with automation |
| Hevy Coach (hevycoach.com) | Strength coaches | $25 for 1 to 10 clients, $50 for 11 to 25, $90 for 26 to 50, $160 for 51 to 100. Clients get Hevy Pro free ([Coachway](https://coachway.io/articles/hevy-coach-review), [Capterra](https://www.capterra.com/p/10015732/Hevy-Coach/)) | Not found | Coaching on top of a popular lifting tracker |
| My PT Hub (mypthub.net) | PT and online coaches, UK/EU | Starter about $25 for 3 clients; Premium about $59 unlimited clients; branding and white-label app are add-ons ([G2](https://www.g2.com/products/my-pt-hub/pricing)) | Not found | Business app for PTs |

Where ForgeForm sits on price (from `founder/facts.md`, may change): Free 3 clients, Solo 10 clients at 59, Pro 30 at 119, Studio 200 at 239. Every paid plan also includes ForgeForm Pro for every active client.

Read that against the table: ForgeForm costs more per client at the small end (59 for 10 versus Hevy Coach 25 for 10, Everfit about 19 to 40 for the same band). It is cheaper at the large end (239 for 200 versus Everfit Studio and Trainerize Pro, which run in the hundreds for similar rosters). The client-Pro bundle is the only reason the small plan is defensible, and it must be stated on the pricing page.

## 2. Feature matrix

Yes / No / Partial / Unknown. "Unknown" means I found no source this session. The ForgeForm column comes from `PRODUCT.md`, `CLAUDE.md` and the docs, so it is about shipped behaviour.

| Feature | ForgeForm | Trainerize | TrueCoach | Everfit | Hevy Coach | My PT Hub |
|---|---|---|---|---|---|---|
| Programme library, assign copies | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |
| Logged sets with weight, reps, RPE visible to coach | Yes | Unknown | Unknown | Unknown | Yes (lifting tracker) | Unknown |
| Nutrition targets plus food diary the coach can see | Yes | Partial (advanced nutrition is a paid add-on) | Unknown | Partial (meal plans are a paid add-on) | No | Unknown |
| Micronutrient tracking in coach view | Yes (client Premium) | Unknown | Unknown | Unknown | No | Unknown |
| Weekly check-in pre-filled from logged data | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |
| End-to-end encrypted chat with attachments | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |
| Progress photos and body measurements | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |
| Coach's own exercise demo videos | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |
| Take client payments inside the app | No | Partial (Stripe add-on) | Partial (transaction fees apply) | Unknown | No | Unknown |
| Branded or white-label client app | No | Partial (one-time $169 add-on) | Unknown | Unknown | No | Partial (add-on) |
| Automation or habit sequences | No | Unknown | Unknown | Partial (Autoflow add-on) | Unknown | Unknown |
| Wearable sync (Apple Health, Garmin, etc.) | No (none found in the docs) | Unknown | Unknown | Unknown | Unknown | Unknown |
| Native iPhone app | No (Android only; confirmed in the "Coach ohne Chaos" campaign brief) | Unknown | Unknown | Unknown | Unknown | Unknown |
| German UI and German legal posture | Yes | Unknown | Unknown | Unknown | Unknown | Unknown |

Honest reading: most "Unknown" cells are cells where I should have opened the vendor pages. Fill them from a 30-minute trial of the three closest rivals before you put any comparison on the website.

## 3. What ForgeForm is still missing

Ranked by how often a coach would hit it in the first month:

1. **Client billing.** The licence is the only Stripe flow. A coach who cannot charge clients in the tool still needs a second app. Trainerize and TrueCoach both sell payments. Build effort: medium (Stripe Connect plus German VAT and invoice rules, `docs/legal-compliance-eu-de.md` already flags VAT as open).
2. **An iPhone app.** There is none; the app is Android only. In a trainer-led product this is worse than a missing feature: every client with an iPhone is lost at the moment they redeem the invite. Effort: medium, needs a Mac runner and the App Store listing.
3. **Wearable and Health data import.** Nothing in the docs. Coaches ask for steps, sleep and heart rate. Effort: medium.
4. **Branded app or at least a branded invite and client page.** Competitors sell it as an add-on. Effort: high for a real white-label app, low for a branded invite page.
5. **Automation and habits** (recurring reminders, habit streaks). Everfit sells it. Effort: medium.
6. **Trust and launch basics, not features:**
   - no testers or testimonials;
   - no Impressum operator identity;
   - the Impressum, terms and withdrawal pages the app now links to return 404 until you publish them;
   - the Trainer Console is not hosted anywhere;
   - Stripe is not live in production;
   - transactional email goes through a personal Gmail account;
   - there is no server-side data export.

   Sources: `PRODUCT.md`, `docs/legal-compliance-eu-de.md`, the "Legal review corrections" session ([rYeti/Fitness_Tracker#144](https://github.com/rYeti/Fitness_Tracker/pull/144)). These block a public launch more than any feature.
7. **Console on a phone.** It exists, but Library, Nutrition and Check-ins sit under a "More" tab (`CHANGELOG.md`, 1.0.2+35). Fine for now.

## 4. Positioning gaps no competitor fully covers (from what I could source)

1. **Check-ins that arrive already filled in from what the client logged.** Why it matters: it removes the Sunday-night adding up. Build difficulty: low for a rival that already stores the data; ForgeForm has it shipped. Head start: about 6 months, estimate. A rival with logged sets and meals needs one report job and a review inbox, then design polish.
2. **EU-first compliance as a selling point** (health-data consent recorded and enforced by the API, no third-party calls from the web bundle, German UI, account deletion that ends the Stripe subscription). Why it matters: German coaches handling client health data are exposed to Abmahnung and GDPR complaints. Difficulty: medium for a US rival, because it touches consent, retention and legal text. Head start: 12 months or more, estimate, but only if the legal pages are finished and published.
3. **Seat model where the client gets Pro too.** Competitors charge the coach per client and give the client little. Difficulty: low to copy as a price move. Head start: weeks. Do not build strategy on it.

## 5. Threat ranking

1. **Everfit: high.** Free to 5 clients undercuts ForgeForm's free 3, has automation and meal-plan add-ons, and ranks on every comparison list. Overlap: high. Funding: Not found.
2. **ABC Trainerize: high.** Widest feature set and payments, backed by a larger parent (ownership not verified this session). Slow-moving and priced by roster, so not a fast follower. Funding: Not found.
3. **Hevy Coach: medium.** Cheapest entry ($25 for 10 clients) and strong lifting-tracker brand, but no nutrition, billing or branded app per [Coachway](https://coachway.io/articles/hevy-coach-review). It would hurt if it added nutrition.

## 6. Recommendations

- **Position to own:** the German-speaking online coach who also coaches nutrition and wants check-ins that do themselves. Own "Sunday night check-in in five minutes" before widening to gyms.
- **Feature to ship first:** the iPhone app. Client billing is the bigger feature gap against Trainerize and TrueCoach. But without iOS, the invite loop that every trainer depends on breaks for part of each roster, and no amount of marketing fixes that. Billing comes after.
- **Competitor to watch:** Hevy Coach. It has the trainee installs, it is cheap, and nutrition is the one gap standing between it and your niche.
