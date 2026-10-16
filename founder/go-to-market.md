<!-- /go-to-market · 2026-10-16 · input: (empty; rerun to fold in founder/landing-page.md, product and stage unchanged since 2026-10-13) -->

# ForgeForm go-to-market

Assumption: trainers launch first, in November 2026, once the 7 to 8 days of launch work in `founder/mvp-scope.md` are done. Non-trainers get their own push in the first week of January 2027, when gym sign-ups usually peak (estimate, not sourced).
Assumption: Germany comes first, then Austria and Switzerland. All posts and assets are in German.
Assumption: nothing about the product, prices or stage has changed since 2026-10-13. This rerun adds three things:
- the landing page that now exists
- a disclosure rule for pilot trainers' posts
- the same no-competitor-names rule the landing page follows

## 1. Launch readiness check

- **Is the MVP enough?** Not yet. The console has no public URL, Stripe isn't in live mode, and the Play listing isn't in production (`founder/mvp-scope.md`). The minimum set is the six Must features there. Everything else waits.
- **Are there enough users?**
  - Non-trainers: Germany's gyms had 11.71 million members in 2024 ([DSSV Eckdaten 2025](https://www.dssv.de/wp-content/uploads/2025/03/pm_eckdaten_2025.pdf)). Plenty.
  - Trainers: their number is Not found. The industry employs 157,700 people (same source), and the BSA academy reports over 275,000 course participants since 1983 ([BSA](https://www.bsa-akademie.de/fileadmin/bsa-akademie/downloads/bp/ueber_uns.pdf)). Ten paying trainers in 90 days is far below any plausible ceiling.
- **The biggest risk:** launching the consumer app into the stores with no reviews, and reading the silence as failure. Non-trainers come through trainers first. Launch where you can hand-hold every user.

## 2. Pre-launch (now to launch, about 3 weeks)

**Where the audience gathers**

| Where | Who | Status | How to use it |
|---|---|---|---|
| Instagram, German PT accounts (#personaltrainer plus a city name) | Trainers | Active | Direct messages, Reels |
| [r/FitnessDE](https://www.reddit.com/r/FitnessDE/) | Non-trainers | About 387k members ([GummySearch](https://gummysearch.com/r/FitnessDE)). Rules still not confirmed (rechecked 2026-10-16: not readable from here, and not found in search) | Ask the moderators before any post about the app |
| [r/personaltraining](https://www.reddit.com/r/personaltraining/) | Trainers, mostly English-speaking | Bars software vendors from promoting apps (mod post, Sep 2024, [mirror](https://reddit.birdcat.cafe/r/personaltraining)) | Read and answer questions only. Never post the app |
| LinkedIn | Studio owners, online coaches | Active | Founder posts in German |
| [FIBO 2027](https://travel2fair.com/exhibitions/fibo/8-april-2027-11-april-2027), Cologne, 8 to 11 April 2027 | Trainers and studios | Confirmed dates. Open to private visitors ([messen.de](https://www.messen.de/de/14733/koeln/fibo/info)) | Walk the floor with the demo on your phone |

A German Facebook group for personal trainers: Not found. Don't spend time searching for one before launch.

**Posts before launch**
1. **Instagram Reel (your account):** 30 seconds, "Sonntagabend-Check-in in 0 Minuten". Screen-record a client's week arriving already filled in.
2. **Instagram carousel:** "WhatsApp vs. ForgeForm: was dein Kunde diese Woche gegessen hat". Five slides comparing the screenshot pile with the console's nutrition view.
3. **LinkedIn post:** "Ich habe [X] Monate an einer App für Personal Trainer gebaut. Ich suche 10 Trainer, die sie zerlegen." Ask for founding trainers, and link the list.
4. **r/FitnessDE, only if the moderators say yes:** "Ich habe eine App gebaut, die Training und Ernährung zusammen loggt. Wer von euch nutzt dafür zwei Apps, und was nervt daran?" Ask the question, and put the app in one line at the end. Don't name the other apps: a post about your own product is advertising, and the landing page avoids naming competitors for the same reason (§ 6 UWG).

**Waitlist**
- **Trainers: yes, a "founding trainer" list.** The reason to join is the 25% founding discount for life, and setup done together on a call. Cap it at 20 places, because the cap makes the reason real.
- **Non-trainers: no.** The app is free. Send them to the store on launch day.

**Assets**
- **Landing page:** the copy is ready in `founder/landing-page.md`:
  - `/` for trainers, with the button "Gründungsplatz sichern" leading to the founding list
  - `/app` for non-trainers, leading to the Play Store

  Build it as a static page on the same Cloudflare account as the console (`founder/mvp-scope.md`). Put the founding-list form on `/` first, because every pre-launch post links there.
- **Demo video:** 90 seconds with German voice-over, on one phone and one laptop:
  1. Send the invite.
  2. The client registers with the code.
  3. The client logs a set and a meal.
  4. The console shows both.
  5. The check-in arrives filled in.
  Stop there. No settings, and no frozen features.
- **Social proof before customers:** give 3 pilot trainers Solo free for 60 days. In return, ask for a 15-minute interview, a one-line quote, and permission to use their name. Those quotes fill email T4 and the two testimonial slots on the landing page. If a pilot trainer posts about ForgeForm on their own Instagram, they must label it "Werbung". The free Solo is a consideration, and paid-for posts have to be marked ([Ratgeber Recht](https://www.ratgeberrecht.eu/aktuell/werbung-auf-social-media-kennzeichnen/)). Your own posts about your own app don't need the label, because they're plainly self-promotion ([CMS, OLG Hamburg](https://cms.law/de/deu/legal-updates/influencer-marketing-keine-werbekennzeichnung-bei-klarer-eigenwerbung)). Not legal advice.

## 3. Launch day

Product Hunt, Hacker News and X don't fit. Their audiences are English-speaking tech readers, not German trainers or gym-goers. A "Show HN" about the encrypted sync would get engineers, not customers. The three that fit:

**Instagram (trainers and non-trainers)**
- Post the demo Reel at 18:00 on a weekday (estimate: after the trainers' last client sessions).
- In stories, post a countdown to the founding list closing.
- Send each person on the founding list a personal direct message with their console link. A blast message won't do.

**LinkedIn (trainers and studios)**
- A German text post with 3 screenshots, Tuesday to Thursday at 8:00 (estimate).
- Format:
  1. The problem in one line ("15 Kunden, 3 Apps, jeden Sonntag eine Tabelle").
  2. What ForgeForm does in three lines.
  3. "Die ersten 20 Trainer zahlen 25 % weniger, für immer."
- Answer every comment within the hour.

**Reddit, r/FitnessDE (non-trainers), in January, if allowed**
- Use the question format from the pre-launch post.
- Reply to every comment with a real answer, not a link.
- If the moderators said no, don't post. One removed promotional post costs more than it brings.

## 4. Post-launch growth (first 90 days)

**Channel ranking**

| # | Channel | CAC (estimate) | Results in | First action this week |
|---|---|---|---|---|
| 1 | Direct messages and gym visits to trainers in one city | €100 to €200 per paying trainer | 2 weeks | List 30 trainers in `[your city]` and send the first 10 messages |
| 2 | The client loop: trainer to clients to consumer Pro | €0 per client | 30 to 60 days | Make the German PDF "Coaching mit mir inkl. ForgeForm Pro" |
| 3 | Trainer schools (BSA-Akademie and DHfPG) | €20 to €60 per trainer | 60 to 90 days | Email BSA and offer students free Solo while they study |
| 4 | German search content for non-trainers | €0 to €10 per user | 60 to 90 days | Publish idea 1 below |
| 5 | Instagram ads for non-trainers | Not known until experiment 3 | 7 days per test | Run only if experiment 3 in `founder/validate-idea.md` clears 8% |

**Content** (German search intent)
1. **"Trainingsplan und Ernährung in einer App":** the two-app setup against one app, without naming the other apps. Share it on r/FitnessDE (if allowed) and as an Instagram carousel.
2. **"Makros berechnen für Muskelaufbau":** a calculator page that ends in "Setz die Ziele direkt in der App". Reuse it as a Reel.
3. **"Personal Trainer Software Vergleich 2026":** ForgeForm against Trainerize, Everfit, TrueCoach and Hevy Coach, using `founder/competitor-matrix.md`, honestly, Unknowns included. A named comparison has to be objective and provable (§ 6 UWG): use only sourced facts, and date every price. Share it on LinkedIn.
4. **"Wöchentlicher Check-in: Vorlage für Personal Trainer":** a free download that also shows the auto-filled version. Use it as lead capture for the founding list.
5. **"Kundendaten auf WhatsApp: was Trainer wissen sollten":** why health data in a chat app is a question worth asking, and what end-to-end encryption changes. It isn't legal advice, so link to a lawyer's article for the legal part. Share it on LinkedIn.

Every piece runs blog, then Instagram carousel, then LinkedIn post, then one email in the trainer sequence.

**Communities and partnerships**
- **Join:**
  - [r/FitnessDE](https://www.reddit.com/r/FitnessDE/), to answer questions as yourself
  - [r/personaltraining](https://www.reddit.com/r/personaltraining/), to listen to what trainers complain about
  - [FIBO](https://www.messen.de/de/14733/koeln/fibo/info) in April 2027
- **Partnership 1:** [BSA-Akademie](https://www.bsa-akademie.de/fileadmin/bsa-akademie/downloads/bp/ueber_uns.pdf). Students training as personal trainers get free Solo until they qualify, and they arrive as trainers already used to ForgeForm.
- **Partnership 2:** independent studios. Germany has 9,127 commercial gyms (DSSV, same source). Offer an owner Studio for the freelance trainers who work in their gym, so one sale brings 3 to 5 trainers.
- **Growth tactic: make the Pro gift the trainer's sales pitch.** Paying trainers advertise "inkl. ForgeForm Pro im Wert von 4,89 € im Monat" to their own prospects. When coaching ends, the client's app offers Pro at €29.99 for the first year, so the trainer's client becomes your customer.

## 5. Launch metrics

Full setup in `founder/metrics-dashboard.md`. Measure everything with SQL on your own database, plus Stripe and RevenueCat.

| Metric | Day 30 | Day 60 | Day 90 | If below target |
|---|---|---|---|---|
| Paying trainers | 2 | 5 | 10 | Double the direct messages, and ask every "no" why |
| Founding-list signups | 15 | 20 (full) | n/a | Rewrite the LinkedIn post around the check-in demo |
| Trainer activation (Active client within 14 days) | 30% | 40% | 50% | Book the setup call (email T5b) for every stalled trainer |
| Coached clients logging weekly | 60% | 65% | 70% | Ask trainers which clients stopped, and call two of them |
| Non-trainer week-1 retention | 25% | 30% | 35% | Watch 3 new users set up the app on a screen share |

## 6. Budget (€0 to €500 a month)

| Item | Month 1 | Month 2 | Month 3 |
|---|---|---|---|
| Pilot gift cards (experiment 2) | €60 | | |
| Instagram ad test for non-trainers (experiment 3) | | €120 | |
| Instagram ads, only if experiment 3 passed | | | up to €300 |
| Hosting (Cloudflare and Brevo free plans) | €0 | €0 | €0 |
| FIBO ticket, set aside for April (estimate) | | | €50 |

- **Free:** direct messages, LinkedIn, Reels, Reddit, content and the schools partnership. At this stage your time beats your money.
- **Worth paying for:** only tests that settle a decision.
- **The one spend under $200: the €120 Instagram ad test for non-trainers.** It decides whether consumer acquisition ever gets a budget. If fewer than 8% of visitors leave an email, you'll have saved every future month's €300 by learning that the non-trainer side grows only through trainers.
