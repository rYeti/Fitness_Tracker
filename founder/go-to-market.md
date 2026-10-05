<!-- /founder:go-to-market · 2026-10-05 · input: ForgeForm Trainer Console: launch to German personal trainers and online coaches first, trainee app second -->

# Go-to-market: ForgeForm Trainer Console, Germany

Assumption: launch date **Tuesday 3 November 2026**: four weeks of preparation, with the 90 days running through the January resolution rush, when trainers take on new clients.
Assumption: the prices in `founder/pricing-strategy.md` (€49 / €99 / €199, founding coaches 40% off) go live before launch.
Assumption: no current user numbers. Targets below are estimates to replace once you have a baseline.

## 1. Launch readiness

**Is the product enough?** Yes for coaches with Android clients. The console already covers the minimum: roster with adherence, session review, workout builder, nutrition, and chat. Nothing more is needed to sell Solo.

**Fix before 3 November:**

1. **iPhone clients.** [iOS was 33.6% of smartphones sold in Germany](https://de.statista.com/statistik/daten/studie/256790/umfrage/marktanteile-von-android-und-ios-am-smartphone-absatz-in-deutschland). So a coach with 10 clients has about 3 on iPhone, and those can only use ForgeForm in the browser. Test the whole client flow in Safari on an iPhone (sign up, join a trainer, log a set, log a meal, chat) and fix what breaks. This is the risk most likely to sink the launch: a coach who can't move their whole roster won't move any of it.
2. **Stripe live.** Prices, the webhook and `STRIPE_PRICE_*` (`docs/trainer-licensing.md`, "Going live"). Prove it with one real checkout.
3. **Play production.** `[Is the app on Play's production track, or internal only?]` Clients can't install an internal-track build.
4. **A data processing agreement (AVV).** German trainers handle clients' health data and will ask for one. Have a template and a privacy page that covers trainer access. `[Check privacy-policy.html covers the trainer relationship]`
5. **A "Leave trainer" button** in the client app. The API supports it; the app doesn't (`founder/landing-page.md`, "Before you publish").

**Are there enough people?** The Bundesverband Personal Training (BPT) estimates [8,000 to 10,000 full- and part-time personal trainers in Germany](https://www.bundesverband-pt.de/bundesverband/haeufige-fragen/), not counting online-only coaches. Estimate: 140 paying trainers at an average of €70 a month is €9,800 MRR, which is 1.4% to 1.75% of that number before Austria and Switzerland. Reachable, but only by talking to trainers one at a time at first.

## 2. Pre-launch (6 October to 2 November)

### Where German trainers gather

| Place | Confirmed | Use it for |
|---|---|---|
| Instagram | Where online coaches market themselves ([Modash list of German fitness creators](https://www.modash.io/find-influencers/germany/fitness)) | Finding and messaging coaches |
| LinkedIn | German trainers and studio owners post business content | Founder posts |
| [r/personaltraining](https://painonsocial.com/subreddits/personal-trainers) | About 156K members, English, international | Product feedback |
| [Bundesverband Personal Training](https://www.bundesverband-pt.de/) | About 349 members, €120/yr, has [software cooperation partners](https://www.bundesverband-pt.de/en/bundesverband/kooperationspartner/) | Partnership |
| [BSA-Akademie](https://www.dhfpg.de/die-hochschule/weiterfuehrende-angebote/bsa-akademie/) / DHfPG | About 200,000 course participants; DHfPG over 8,400 students | Partnership |
| [FIBO](https://www.fibo.com/germany/de-de.html), Cologne | 8 to 11 April 2027, with a free matchmaking platform | Meetings, after the 90 days |

I couldn't confirm an active German-language Reddit for trainers, so none is listed. Check r/personaltraining's sidebar rules yourself before posting; this session couldn't load Reddit.

### Posts before launch

1. **LinkedIn, week of 6 Oct:** why you're building it. One problem you saw (training in one app, food in another, check-ins on WhatsApp) and one console screenshot. German.
2. **LinkedIn, week of 13 Oct:** a carousel, "What online coaching software costs in Germany". Use the sourced table from `founder/pricing-strategy.md`. It's useful on its own, which is why it gets shared.
3. **Instagram Reel, week of 20 Oct:** 30 seconds, a phone logging a set and the console updating beside it. No voiceover needed; German captions.
4. **r/personaltraining, week of 20 Oct:** a feedback post: "I built a coaching console that shows training and nutrition together. What would stop you switching?" Say you built it, add screenshots, and only include a link if the rules allow it.
5. **LinkedIn, 27 Oct:** "25 founding-coach places: 40% off for a year and I'll set up your first client with you."

### Waitlist

**No.** The free plan works today, so a waitlist only delays people. Use a **founding-coach application** instead: a short form (name, Instagram, client count, current tool). The reason to apply is the 40% discount and a personal onboarding call. It also gives you a list to message.

### Assets

- **Landing page:** `founder/landing-page.md`, in German.
- **Demo video:** 90 seconds, screen-recorded. Show, in this order: a client on Android logging a set with RPE, the set appearing in Session Review, the client's day in Nutrition, then a voice note in chat. German captions. End on "3 Kunden kostenlos".
- **Social proof before customers:** onboard the first 5 coaches on a call, then ask after 30 days for a quote that includes a number (check-in time, clients retained). Ask for nothing before they've used it.

## 3. Launch day: Tuesday 3 November

Three platforms fit. Product Hunt, Hacker News and X don't: German personal trainers aren't there, and a #5 on Product Hunt brings developers, not coaches.

**LinkedIn (main channel).** Post at 08:00 (Estimate: weekday mornings suit a business audience). German text post, 150 to 200 words: the problem, what the console does, the founding-coach offer and how many places are left, with the demo video attached natively. Put the link in the first comment, not the post. Reply to every comment within the hour. Tag the founding coaches who've agreed to it, and nobody else.

**Instagram.** The demo Reel, plus a Story with a link sticker to the application form. Then message 20 of the coaches you've engaged with over the past month (see channel 1), each with a personal note, not a template.

**Reddit, r/personaltraining.** A follow-up to your pre-launch feedback post: "You told me X, here's what I changed." Only if the rules allow a launch post.

## 4. Post-launch: first 90 days

### Channel ranking

| # | Channel | CAC (Estimate) | Results in | First action this week |
|---|---|---|---|---|
| 1 | **Direct outreach to German online coaches on Instagram**, followed by an onboarding call | €0 cash, about 2 hours per paying coach | 1 to 2 weeks | List 50 German coaches with 1k to 20k followers who sell coaching that includes nutrition |
| 2 | **LinkedIn founder posts**, 2 a week in German | €0 | 4 to 8 weeks | Write posts 1 and 2 above |
| 3 | **Education partner (BSA-Akademie / DHfPG):** free Solo for students during their trainer course | €0 to €10 per trainer signup | 2 to 4 months | Email their partnerships contact with a one-page offer |
| 4 | **Bundesverband Personal Training cooperation:** a member discount like [the one medo.check has](https://www.bundesverband-pt.de/en/bundesverband/kooperationspartner/) | €0, plus the discount | 1 to 3 months | Ask the BPT office what a cooperation requires |
| 5 | **German SEO** (see Content) | €0 cash, about 4 hours per article | 3 to 6 months | Publish the pricing calculator |

Paid ads come after channel 1 shows which message converts. Until then, ad spend only tells you about the ad.

### Content

German, aimed at what trainers already search for:

1. **"Online-Coaching Preise kalkulieren"**: a calculator. Clients × price minus software and tax. Share on LinkedIn; reuse as an Instagram carousel.
2. **"Online-Coaching-Software Vergleich"**: the sourced price table, with prices checked again before publishing. Describe others' features factually and link their pricing pages; comparative advertising has to be objective and verifiable.
3. **"Trainingsplan-Vorlage für Personal Trainer"**: 3 free plans (beginner full body, upper/lower, 5x5) built in the console, so the download is also a demo.
4. **"Kundendaten und DSGVO für Personal Trainer"**: what trainers must do when they hold clients' health data. Explain the rules; don't claim ForgeForm is compliant until a lawyer has checked it. Share in the BPT network.
5. **"Makros für Kunden berechnen"**: a guide, ending on the console's nutrition view.

### Communities and partnerships

- Join: [r/personaltraining](https://painonsocial.com/subreddits/personal-trainers), [Bundesverband Personal Training](https://www.bundesverband-pt.de/), and the [Personal Trainer Community](https://eginhard-kiess.de/personal-trainer-community/) (exists; activity not confirmed).
- Partnerships: BSA-Akademie / DHfPG for students; BPT as cooperation partner.
- **Product-specific tactic:** every trainer brings 10 to 30 people into the trainee app, and a client who stops coaching keeps the app. Turn that into a loop. Add a line to the trainee app's Settings, "Are you a trainer? Coach your clients with ForgeForm", linking to the coach page. Note that a trainee account can't become a trainer account, so the page has to say "sign up separately as a trainer".

## 5. Launch metrics

All targets are estimates to revise after day 30. The tools are queries on the API's database (`TrainerLicences`, `TrainerClients`) plus the Stripe dashboard.

| Metric | Day 30 | Day 60 | Day 90 | If below target |
|---|---|---|---|---|
| Trainer signups (free) | 15 | 40 | 80 | More outreach volume; test a second post angle |
| Activation: trainers with 1 or more clients joined within 7 days | 40% | 45% | 50% | Join the setup call yourself; find which step stops them |
| Clients per active trainer | 2 | 3 | 4 | Ask why the rest of the roster didn't move (likely iPhone) |
| Paying trainers | 3 | 10 | 25 | Ask the trial users who didn't pay, by phone |
| Clients logging something weekly | 60% | 60% | 65% | Look at what the client app asks of them on day 1 |

For a full setup, run `/founder:metrics-dashboard`.

## 6. Budget: €0 to €500 a month

| Spend | Monthly | Why |
|---|---|---|
| Outreach, LinkedIn, Reddit, content | €0 | Your time is the channel |
| Paid onboarding sessions with coaches | €150 | See below |
| Meta ads boosting the demo Reel to German trainers | €200, from month 2 | Only once outreach shows which message converts |
| Google Ads on "Online Coaching Software" | €150, from month 2 | Captures people already searching |

**Best spend under $200: €150 for five 45-minute paid sessions with German online coaches (€30 each),** in which you set up their real first client with them. You get five activated trainers, the exact place each one gets stuck, and five people you can later ask, with nothing promised in return, for a quote. Pay for the time, never for the testimonial, and say so to them.
