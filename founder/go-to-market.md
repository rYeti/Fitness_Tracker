<!-- /go-to-market · 2026-10-21 · input: go-to-market plan with competitor intel on what the app is still missing; context from the repo's .md files and the sessions "Brand review", "Campaign plan" (Coach ohne Chaos) and "Legal review corrections and open items" -->

# ForgeForm Trainer Console: go-to-market plan

This plan sits on top of the 12-week campaign brief **"Coach ohne Chaos"** (private page: https://claude.ai/artifact/7sSTUgm7VWExcaYpJ3Aix8), which already sets the calendar, messages and KPIs. It does not repeat the brief. It adds what the competitor research changes, and it reconciles the brief with what has shipped since. Where the two differ, this file says so.

Assumption: stage is pre-launch, no trainers, testers or waitlist (`founder/facts.md`).
Assumption: audience is independent PTs in Germany and DACH with 5 to 30 clients, as in the campaign brief.
Not verified: subreddit activity and each platform's current self-promotion rules. Read each community's rules and last week of posts before posting.
Not read: a fourth session link you sent could not be matched to a session I can open.

## 1. Launch readiness

**Features:** enough for a first trainer with 3 to 10 Android clients who takes payment elsewhere. The feature gaps against competitors (client billing, wearables, branded app) are in `founder/competitor-matrix.md`; none stops that trainer.

**Status of the blockers in the campaign brief, as of 2026-10-21:**

| Blocker | Status | Source |
|---|---|---|
| Console not hosted (no deploy step in `web.yml`) | Open | `CLAUDE.md`, campaign brief |
| Impressum and privacy policy text | Open. The app now links to `/impressum`, `/terms`, `/terms#withdrawal`, which 404 until published | Legal session, #144 |
| Paid plans sellable (Stripe live, AGB, withdrawal, VAT, price before checkout) | Partly fixed. Checkout now collects address and VAT ID; tax switches on with `STRIPE_COLLECT_TAX`. AGB, withdrawal text and the operator decision are open | [rYeti/Fitness_Tracker#144](https://github.com/rYeti/Fitness_Tracker/pull/144) |
| No iOS app | Open | Campaign brief |
| Email from a personal Gmail account, no double opt-in | Open | `docs/legal-compliance-eu-de.md` |
| Studio seats: 100 in code, 200 in your price list | Open | `PRODUCT.md` |

**Biggest risk:** iOS. Competitor research makes it sharper. Trainerize, TrueCoach, Everfit and Hevy Coach all serve iPhone clients, so a trainer comparing tools will drop ForgeForm the first time a client says "I have an iPhone". The campaign's mitigation (recruit trainers whose clients are mostly on Android, say it plainly on the page) is right for the 12 weeks. Decide on iOS by week 8, as the brief says, and treat it as the first build item after launch.

## 2. What the competitor research changes in the campaign

1. **Free tier.** Everfit is reported free up to 5 clients and Trainerize free for 1 ([QuickCoach](https://www.quickcoach.fit/everfit-pricing-2026.html), [FitBudd](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives)). ForgeForm's free 3 is fine. Don't lead ads with "free"; lead with the pre-filled check-in.
2. **Small-roster price.** Solo at 59 for 10 clients is about twice Hevy Coach ($25 for 10, [Coachway](https://coachway.io/articles/hevy-coach-review)). The campaign's note to keep the effective price near 4.89 per seat holds only if "Pro included for every client" is said next to the price every time. Run `/pricing-strategy` before week 8, when paid plans go live.
3. **Add-on pricing is a message.** Competitors charge extra for nutrition, meal plans, automation and branding ([QuickCoach](https://www.quickcoach.fit/everfit-pricing-2026.html), [FitBudd](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives)). ForgeForm includes nutrition targets, meal templates and check-ins in every plan. Add to the brief's messages: "Nutrition included, no add-ons." Verify each competitor claim on their own page before putting it in an ad; comparative advertising in Germany must be accurate (§6 UWG).
4. **German and GDPR is the one position the English-led tools don't advertise** (Unknown for all of them in the matrix). Keep it the brief's core message, with only verifiable claims: servers in Frankfurt, end-to-end encrypted chat, no ad trackers in the console.
5. **Comparison content.** Add one German page per competitor ("Trainerize Alternative auf Deutsch", "Everfit Alternative") from week 7, written only after a hands-on trial of each.

## 3. Founding trainers

The brief's founding programme (20 to 30 trainers, onboarding call each) replaces the 10-trainer beta in my earlier draft. One correction carried from the brief and `CLAUDE.md`: if founding trainers get a paid plan free, do it as a Stripe coupon or credit. Premium must come only from a paid, current licence, so it is never a code change.

What to ask each founding trainer in week 2 and week 6, so the matrix's "Unknown" cells fill themselves:
- Which tool did you use before, and what did it cost?
- What made you stay with it or leave it?
- What would make you pay for ForgeForm today? (Listen for billing, iOS and wearables.)

Use `/user-interviews` for the script.

## 4. Launch platforms

The brief's channels stand: Instagram DMs, PT Facebook groups, education partners (BSA-Akademie/DHfPG, IST, safs & beta), German SEO, Reels, Meta ads from week 6. Added from this research:

- **LinkedIn**, weekly from launch week (23 Nov). German PT business owners use it, and it costs nothing. One story and one image per post (the filled check-in), link in the first comment, Tuesday to Thursday morning CET.
- **Reddit, English**: [r/PersonalTrainer](https://www.reddit.com/r/personaltrainer/), [r/OnlineFitnessCoaching](https://www.reddit.com/r/OnlineFitnessCoaching/). Ask questions and answer them; disclose that you built the tool; don't post links unless the rules allow. Use the answers for copy and for the matrix.
- **Product Hunt: skip during the campaign.** Coaches don't browse it. Consider it in 2027 when the English site and iOS exist.
- **Skip** Hacker News and X for this audience.

## 5. Channel ranking for the first 90 days (CAC is an estimate)

| # | Channel | Estimated CAC | Time to results | First action this week |
|---|---|---|---|---|
| 1 | Direct DMs to German PTs | 0 cash, about 1 hour per activated trainer | 1 to 2 weeks | Write the 50-name list and send 10 DMs (brief, week 1) |
| 2 | Trainer to client invite loop | 0 | Immediate per trainer | Write the invite message template and say "Android" in it |
| 3 | Education partners | 0 to sponsorship | 2 to 6 months | Email one school about a guest lesson on GDPR-compliant online coaching |
| 4 | German SEO and comparison pages | 0 cash | 3 to 6 months | Draft "Check-ins im Online-Coaching" |
| 5 | Meta ads | 40 to 150 EUR per activated trainer, estimate | 4 weeks | Nothing until week 6 and an activation-rate read |

**Growth tactic specific to ForgeForm:** the client's first screen after redeeming an invite should name the trainer, for example "Nina coaches you in ForgeForm". Each client has gym friends who train other people, and that screen reaches them at no cost.

## 6. Metrics

Use the brief's KPI table (50 activated trainers, 150 signups, 250 clients by invite, 60% invite redemption, 12 paid licences, 70% day-30 retention), measured from the API database. Two additions from this research:

| Metric | Day 30 | Day 60 | Day 90 | Tool | If below target |
|---|---|---|---|---|---|
| Invites lost to iPhone (trainer reports) | Track | Track | Under 20% of invites | Founding-trainer calls | Bring the iOS decision forward |
| Trainers who name a competitor they left | 5 | 15 | 30 | Registration "how did you hear" field plus calls | Fill `founder/competitor-matrix.md` from what they say |

Run `/metrics-dashboard` for the weekly review page.

## 7. Budget (0 to 500 EUR a month)

The brief's €0 path stands. Fixed costs before any marketing spend:
- the legal texts (lawyer or generator service);
- an email provider on your own domain, replacing Gmail;
- hosting for the console.

Best single spend under 200 EUR: the legal texts. They clear the Impressum and terms 404s the app already links to, they make paid plans sellable in week 8, and "GDPR from Germany" is the one position competitors don't hold.

## 8. Things for you to decide this week

1. **The operator.** Sole trader or company. The Impressum, AGB and Stripe Tax all wait on it.
2. **The web host.** Add the deploy step to `web.yml`; the host must rewrite unknown paths to `/index.html`.
3. **Studio seats.** 100 or 200, then make the code and the price list agree.
4. **iOS.** Build it in 2027 Q1, or say "Android only" on every page until then.

Next skills that would use this: `/pricing-strategy` (Solo at 59 for 10 clients against reported $25 to 70 rivals), `/user-interviews` (founding-trainer call script).
