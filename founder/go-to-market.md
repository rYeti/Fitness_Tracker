<!-- /go-to-market · 2026-10-22 · input: rerun after a Playwright feature check of both clients (founder/feature-check.md) -->

# Go-to-market: ForgeForm, trainers and solo users

This sits on top of the 12-week campaign brief **"Coach ohne Chaos"** (26 Oct 2026 to 17 Jan 2027, target 50 activated trainers; private page https://claude.ai/artifact/7sSTUgm7VWExcaYpJ3Aix8). That brief covers trainers. This plan adds the solo app channel and ties the two together.

Not verified this session: subreddit activity and each platform's self-promotion rules. Check both before posting.

## 1. Launch readiness

| Item | Trainers | Solo users | Status |
|---|---|---|---|
| Product | Enough | Enough | Shipped |
| Console hosted | Needed | n/a | **Open** |
| Public Play listing (production, DE/EN screenshots, data-safety form) | Clients need it too | Needed | **Unknown**: releases go to the internal track |
| iOS | Clients on iPhone are lost | Half the audience is out (iOS share not checked) | **Open** |
| Impressum, terms, withdrawal pages (the app links to them; they 404) | Needed | Needed | **Open** |
| Stripe live, VAT | Needed | n/a (store billing) | Partly done in #144 |
| Email provider (not personal Gmail) | Needed | Needed | **Open** |
| D1: Cycle plans with a rest day don't sync (`founder/feature-check.md`) | Trainers don't see the client's sets | History and second devices break | **Open, found 2026-10-22** |
| D2: invented weight progress on new accounts | n/a | The first screen is wrong | **Open, found 2026-10-22** |
| D5: Pro can't be bought or seen in the web app | n/a | Solo revenue is Android only | **Open, by design today** |

**Biggest risk:**
- **Trainers:** iOS.
- **Solo users:** going public with zero ratings in a category led by YAZIO, with about 2M weekly users in Germany ([Sensor Tower](https://sensortower.com/blog/2025-q2-unified-top-5-health%20and%20fitness-revenue-de-600af518241bc16eb8dce802)). An app with no ratings ranks nowhere.

The fix for both is the same order:
0. fix D1 and D2, which the browser check found and which hit exactly the users this plan brings in;
1. trainers first;
2. each trainer installs the app for 3 to 30 clients;
3. those clients produce the first ratings;
4. only then push solo acquisition.

## 2. Pre-launch (weeks 1 to 4 of the campaign)

**Trainers:** as in the brief:
- 50-name list and personal DMs;
- 20 to 30 founding trainers with onboarding calls;
- education partners (BSA-Akademie/DHfPG, IST, safs & beta);
- landing page live with an Impressum.

**Solo users:**
- **Store listing first.** Use the copy from `founder/landing-page.md` Part A.
  - Title "ForgeForm: Gym & Kalorien".
  - 8 screenshots in German and English: progress screen first, then barcode scan, workout log, plan, Pro.
  - Run a Play store listing experiment on the first screenshot.
- **In-app rating prompt:** after a user's 5th logged workout, never on the first day. Store guidelines say it may not be triggered by a button; check each store's rules.
- **Communities (verify first):**
  - [r/Fitness_DE](https://www.reddit.com/r/Fitness_DE/);
  - [r/Kraftsport](https://www.reddit.com/r/Kraftsport/);
  - [r/loseit](https://www.reddit.com/r/loseit/) for the English side.

  Only answer questions honestly ("I built a free app that does both, here's why"), where the rules allow it.
- **No waitlist.** The app exists. Send people to the store.

**Five posts before launch:**
1. LinkedIn: "How I stopped adding up check-ins on Sunday night" (trainers).
2. Instagram Reel: a 30-second screen recording of a check-in filling itself in (trainers).
3. Reddit r/Fitness_DE: "Training and calories in one app? What do you use?" A real question; use the answers for copy (solo).
4. Blog: "Kalorienzähler und Trainingsplan in einer App: so geht's" (solo search intent).
5. Blog: "Wöchentliches Check-in für Online-Coaches" (trainer search intent).

## 3. Launch (week 5, 23 Nov)

1. **LinkedIn (trainers).**
   - Founder story with the check-in image.
   - Link in the first comment.
   - Tuesday to Thursday, 8 to 9 am CET.
   - Tag founding trainers who agreed.
2. **Instagram (both).**
   - Trainers: founding trainers post their own workflow.
   - Solo: a Reel showing one week of logs turning into the progress screen.
3. **Reddit (solo, rules permitting).**
   - A disclosed "I built this" post where self-promotion threads are allowed.
   - Otherwise answers in existing threads only.

**Skipped:** Product Hunt, Hacker News and X. Wrong audience for both.

## 4. First 90 days

**Channel ranking (CAC figures are estimates):**

| # | Channel | Side | CAC | Time to results | First action this week |
|---|---|---|---|---|---|
| 1 | Personal outreach to PTs | Trainers | 0 cash, about 1 h per activated trainer | 1 to 2 weeks | 10 DMs, after D1 and D2 are fixed |
| 2 | Trainer invites | Solo app | 0 | Immediate | Invite template that says "Android" |
| 3 | Play Store search (ASO) in German | Solo | 0 | 1 to 3 months | Write the listing, run the screenshot experiment |
| 4 | German SEO and comparison pages | Both | 0 | 3 to 6 months | Draft the two blog posts above |
| 5 | Google Play ads (App campaigns) | Solo | about 1 to 3 EUR per install, estimate; 40 to 100 EUR per paying user, estimate | 2 weeks | Not before 20 ratings |

**Content to match search intent:**
- Solo:
  - "Kalorienzähler ohne Werbung";
  - "Trainingsplan App kostenlos";
  - "Hevy oder Strong Alternative mit Kalorienzähler" (only after testing both).
- Trainers:
  - "Online-Coaching Software DSGVO";
  - "Check-in Vorlage für Online-Coaches".

Reuse each post as a LinkedIn post (trainers) or a Reel (solo).

**Partnerships:**
1. Certification schools, for trainers (in the brief).
2. Open Food Facts: contribute missing German products and say so publicly. It improves the scanner and builds credibility with the open-data community.

**Proof you can show now:** the browser check verified the whole bridge (invite code, consent, history carried over, encrypted chat, targets, a pre-filled check-in), so the demo video can be recorded from real screens today.

**Growth tactics specific to ForgeForm:**
- **Bridge from solo to coached:** after 4 weeks of logging, a single line in Settings: "Training with a coach? Enter their invite code." A coached client pulls their trainer into the console.
- **Bridge from coached to store rating:** coached clients are your most engaged users. Ask them for the store rating first.

## 5. Metrics

| Metric | Day 30 | Day 60 | Day 90 | Tool | If below |
|---|---|---|---|---|---|
| Activated trainers | 10 | 25 | 50 | Database | Screen-share 3 trainers; fix the step they stop at |
| Invite redemption | 50% | 55% | 60% | Database | Ask which clients didn't join; if iPhone, move iOS forward |
| Store ratings (count, average) | 10, 4.3 | 30, 4.4 | 60, 4.5 | Play Console | Fix the top complaint, then re-prompt |
| Solo week-2 logging (3+ days in week 2) | 25% | 28% | 30% | Database | Read S4 email replies; fix the named screen |
| Paid: trainer licences and Pro subscribers | 0 and 3 | 3 and 8 | 12 and 15 | Stripe, RevenueCat | Call trainers who cancelled; review the paywall copy |

Full setup: `founder/metrics-dashboard.md`.

## 6. Budget (0 to 500 EUR a month)

**Fixed first, not marketing:**
- legal texts;
- an email provider;
- hosting;
- the Apple Developer account for iOS (99 USD a year, general knowledge; confirm on Apple's site).

**Free:**
- outreach;
- LinkedIn;
- Reddit;
- ASO;
- blog posts;
- the store listing experiment.

**From week 8, if the numbers hold:** 200 EUR a month on Google Play App campaigns in German, only after the listing has 20 or more ratings at 4.3 or higher. Before that the money buys installs that leave.

**Best single spend under 200 EUR:** the legal texts. Both audiences hit 404s without them, paid plans can't be sold without them, and "GDPR from Germany" is the one claim rivals don't make.
