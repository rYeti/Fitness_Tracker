<!-- /go-to-market · 2026-11-09 · input: low-budget marketing plan for Germany; brand new app, no visibility, no community; one plan for trainers with clients, one for users without a trainer; budget preference €0; Play going public today; trains at a gym, no network, knows no PTs there; written content preferred, screen recordings with possible AI voice-over; Pro €4.89/month plus a yearly plan; trainer plans €/month and live in Stripe; OK with DMs and in-person outreach; trainers and users weighted equally -->

# ForgeForm go-to-market: Germany, €0 budget

Assumption: "launch" is the day the Android app goes public on Google Play (expected 2026-11-09). There is no separate launch event.
Assumption: the yearly Pro price exists but I don't know it, so this plan quotes only €4.89 a month.
Assumption: you have about 8 to 10 hours a week for marketing. Every channel below costs time, not money.

## 1. Launch readiness

**Is the product enough?** Yes, for both audiences. Solo users get workout plans and logging, personal bests, a food diary with barcode scanning and a German verified food list, weight, measurements, photos, charts, an adaptive calorie target and import from FitNotes and Hevy, in English and German. Trainers get a browser console: roster, encrypted chat, workout builder, programme library, session review, nutrition targets, pre-filled weekly check-ins. Free for 3 clients.

**Enough people to reach?**
- Trainers: one business directory lists 13,366 personal trainers in Germany ([Poidata, 2026](https://poidata.io/report/personal-trainer/germany)). Estimate: if 30% coach clients online or hybrid, that's about 4,000 trainers. Ten paying trainers is 0.25% of them.
- Users: Germany had 12.36 million gym members at the end of 2025 ([Statista/DSSV](https://de.statista.com/infografik/24222/anzahl-der-mitglieder-in-fitnessstudios-in-deutschland)). There's no shortage of potential users. The hard part is being seen.

**The risks most likely to sink it, in order:**
1. **No iPhone app.** Every trainer has iPhone clients. Today those clients use the web app, which has no push notifications and can't buy Pro. A trainer who can't onboard half their roster won't pay. Say so up front and point to `forgeform.de/app`.
2. **Zero Play reviews.** A listing with no rating converts badly. Your first 20 users need to be people you can ask for an honest review. Never pay or reward anyone for a review: Play's policy forbids it.
3. **German advertising law.** Under §7 UWG, an advertising email without prior consent is unlawful, including to businesses ([§7 UWG](https://www.gesetze-im-internet.de/uwg_2004/__7.html)). Contact trainers one at a time through Instagram DMs or their own contact forms, never with a bulk cold email list.

## Plan A: trainers and their clients

The goal is 10 trainers each running at least 1 real client, and 2 to 5 of them paying, by day 90. Each trainer also brings 3 or more clients onto Play, which helps Plan B.

### Weeks 1 to 2: closed beta ("Gründungs-Coaches")

**Where German trainers gather**
- Instagram: German online coaches post under location hashtags (`#personaltrainerberlin`, `#personaltrainermünchen`, `#onlinecoachingdeutschland`, `#personaltraineraugsburg`). Start with Augsburg and Munich: you can meet those trainers in person.
- [r/personaltraining](https://www.reddit.com/r/personaltraining/) (63k members, in English, used by trainers) and [r/OnlinePersonalTrainer](https://www.reddit.com/r/OnlinePersonalTrainer/). Read each sidebar before posting.
- Your own gym. You don't know its trainers yet, but the front desk does. Ask who coaches online.

**The offer:** "Gründungs-Coach" (founding coach). Free Solo plan (10 clients) for 3 months, in exchange for one 20-minute feedback call a month and an honest quote if they like it. Cash cost is €0. Create a 100% coupon in Stripe and cap it at 10 trainers.

**DM script (German, personal, one at a time):**
> Hi [Name], ich habe ForgeForm gebaut: Deine Kunden loggen Training und Essen in der App, du siehst alles im Browser, und der wöchentliche Check-in kommt schon ausgefüllt bei dir an. Ich suche 10 Coaches, die es 3 Monate kostenlos mit echten Kunden testen und mir ehrlich sagen, was fehlt. Hättest du Lust auf einen 15-Minuten-Call?

Send 10 a day, 5 days a week. Estimate: a 5 to 10% reply rate gets 5 to 10 calls in two weeks.

**Posts to publish before the first trainer joins**
1. LinkedIn (German): founder story. "Ich trainiere in Augsburg, habe gesehen, wie Coaches Check-ins in WhatsApp zusammensuchen, und eine Konsole dafür gebaut." Include a screenshot of the check-in inbox.
2. r/personaltraining (English): "How long does your weekly check-in take per client?" A question only, with no link. Use answers as copy.
3. Instagram carousel on your own ForgeForm account: "Ein Check-in, der sich selbst ausfüllt", 5 screenshots.

**Waitlist:** no. The console is live, so anyone who's interested can sign up today. A waitlist would only slow them down.

**Assets**
- The trainer landing page exists (`founder/landing-page.md`, built at forgeform.de). Add one line to the FAQ about iPhone clients using the web app.
- Demo: a 60-second screen recording with German captions (an AI voice is optional). Show: invite link → client logs a set on the phone → it shows up in the console → check-in inbox with filled-in figures → assigning a programme from the library.
- Social proof: the founding coaches. `[Quote from a founding coach: minutes per check-in before and after]`. Until you have one, show the privacy facts (encrypted chat, access only while the relationship is active) and the free tier.

### Launch for trainers (weeks 3 to 4)

Fits: **LinkedIn, Instagram, Reddit.** Skip Product Hunt, Hacker News and X: few German coaches are there.

- **LinkedIn:** a German text post from you, published Tuesday to Thursday morning. Before and after: "Sonntagabend Check-ins: 3 Stunden. Mit ForgeForm: [Wert aus der Beta]." Add the demo video natively, not as a link, and put the link in the first comment.
- **Instagram:** a Reel made from the demo video. Tag each founding coach who agrees to be tagged.
- **Reddit r/personaltraining:** only in a thread where self-promotion is allowed, or after asking the mods. Format: "I built a coaching console. Here's what 10 trainers taught me in a month", with lessons first and the link at the end.

### First 90 days for trainers

- **Price angle:** Solo is €59 a month for 10 clients and includes Pro for every client. Coachway advertises €69 a month for 5 clients plus €9 for each extra client ([Coachway, a competitor's own page](https://coachway.io/de/trainerize-alternativen/)), which comes to €114 for 10. Trainerize prices in USD and charges extra for nutrition ([Costbench](https://costbench.com/software/gym-management/trainerize/)). Put "Auf Deutsch, Ernährung inklusive, Chat Ende-zu-Ende verschlüsselt" on the landing page and in DMs.
- **Founding-coach referral:** when a beta coach converts, give them a month free for each trainer they refer who also converts.
- **Tactic specific to ForgeForm:** the Free plan's 3 clients are your viral loop. Each trainer's invite link puts 3 or more people in front of a ForgeForm install page. Make sure the invite page and the app's first screen say "Dein Coach nutzt ForgeForm".

## Plan B: users without a trainer

The goal is 1,000 German installs, 50 Play reviews and 15 Pro subscribers by day 90.

### Weeks 1 to 2: get the listing right and gather your first 20 users

- **Play listing in German:** the title and short description carry the search words. Suggested short description: "Trainingsplan, Kalorienzähler mit Barcode-Scanner und Gewicht in einer App. Import aus FitNotes und Hevy." Use 6 German screenshots, each with a one-line caption.
- **Your gym:** a printed A5 card with a QR code on the notice board, if the studio allows it (home printer, €0). Talk to the 5 to 10 people you see every week: ask them to try it for two weeks and leave an honest review if it helps.
- **Waitlist:** no. The app is public.

**Posts before and on launch**
1. [r/FitnessDE](https://www.reddit.com/r/FitnessDE/) (387k members, [snapshot July 2026](https://gummysearch.com/r/FitnessDE)): "Ich habe eine Trainings- und Ernährungs-App gebaut, weil ich zwei Apps leid war. Feedback?" Read the rules first. If self-promotion is banned, message the mods and ask whether a feedback post is allowed. Answer every comment.
2. r/FitnessDE, two weeks later, a post with no link: "Wie ich nach 6 Monaten FitNotes meine Daten mitgenommen habe". Mention the app only if someone asks.
3. Instagram/TikTok/YouTube Shorts: one silent screen recording with German captions, "Barcode scannen → Makros sofort im Tagebuch".

### First 90 days for users

**Content that matches German search intent**

| Content | Search intent | Where to share and reuse |
|---|---|---|
| "FitNotes / Hevy Daten in ForgeForm importieren" (guide page on forgeform.de/de) | switching apps | r/FitnessDE when someone asks; becomes a Short |
| "Kalorienbedarf adaptiv berechnen: warum der Rechner oft daneben liegt" | TDEE calculation | r/abnehmen if it exists and allows it; carousel |
| "Trainingsplan-App ohne Abo-Zwang: was kostenlos geht" (honest list of free features) | free workout app | Play listing copy; Reddit answers |
| "Check-in-Fragen für Online-Coaching" (free template, for trainers) | coaching template | LinkedIn, r/personaltraining; links to Plan A |
| "Trainerize-Alternative auf Deutsch" (fair comparison table) | comparing tools | DMs to trainers; LinkedIn |

Build each as a static page on the existing website: free, and no third party.

**Partnerships**
1. [Open Food Facts](https://world.openfoodfacts.org/): ForgeForm already uses its data. Contribute missing German products scanned in-app, and ask to be listed among apps that reuse their data.
2. Hochschulsport at Uni Augsburg: offer it to strength-course students through course leaders.

## Channel ranking (both plans)

CAC is €0 in cash for every channel. The column shows time per signup instead, and it's an estimate.

| # | Channel | Plan | Hours per signup (estimate) | Results in | First action this week |
|---|---|---|---|---|---|
| 1 | Instagram DMs to German coaches | A | 1 to 2 h per beta trainer | 1 to 2 weeks | List 50 coaches from 4 hashtags, send 10 DMs |
| 2 | German Play listing (ASO) | B | ~0 once done | 2 to 6 weeks | Rewrite the title, short description and screenshots in German |
| 3 | r/FitnessDE and r/personaltraining | A+B | 0.1 to 0.5 h per install | days | Read both rulebooks, comment helpfully for a week before posting |
| 4 | Short screen recordings (Reels, Shorts, TikTok) | A+B | unknown until tested | 4 to 8 weeks | Record the barcode → diary clip, 20 seconds |
| 5 | German guide pages on forgeform.de | A+B | ~0 later | 2 to 4 months | Write the FitNotes/Hevy import guide |

## Launch metrics

All targets are estimates. There's no data yet to base them on.

| Metric | Day 30 / 60 / 90 | Tool | If below target |
|---|---|---|---|
| Trainer accounts created | 10 / 25 / 50 | API database (count of `TrainerLicence` rows) | Double DMs; test the second hook (price vs. Coachway) |
| Trainers with at least 1 active client | 4 / 10 / 20 | API database (Active `TrainerClient`) | Call each stuck trainer; usually the iPhone client problem |
| Paying trainers | 0 / 2 / 5 | Stripe dashboard | Ask the beta coaches what would make them pay; check the Solo price |
| German Play installs | 150 / 400 / 1,000 | Play Console acquisition reports (tag links with a UTM `referrer`) | Redo listing screenshots; post the next Reddit piece |
| Users logging in days 2 to 7 after signup | 25% / 30% / 35% | API database (a workout or meal logged in week 1) | Watch 3 new users use it; fix the first screen they get stuck on |

For a full setup, run `/metrics-dashboard`.

## Budget

**Split at €0:** all time, about 60% on Plan A (DMs, calls, the beta) and 40% on Plan B (listing, Reddit, clips) for weeks 1 to 4. After that, move time toward whichever has the better metric.

**Free:** everything above: Stripe coupons, home-printed QR cards, the phone's screen recorder, free-tier AI voices.

**Worth paying for, if you ever spend:** nothing until 10 trainers are active. Ads without reviews burn money.

**One spend under €200, if you choose to:** about €100 to €150 (estimate, unsourced) for a German online coach with 5k to 20k followers. They run 3 to 5 real clients on ForgeForm for a month and post an honest story at the end, marked "Werbung" as German law requires. It's the only spend that serves both plans: one trainer case study for Plan A, and 3 to 5 installs plus their audience for Plan B.
