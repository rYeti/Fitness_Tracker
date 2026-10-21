<!-- /go-to-market · 2026-10-21 · input: go-to-market plan with competitor intel on what the app is still missing; read all .md files for context -->

# ForgeForm Trainer Console: go-to-market plan

Assumption: stage is pre-launch. No trainers, testers or waitlist yet (`founder/facts.md`).
Assumption: the audience is German-speaking online coaches and PTs with 3 to 50 clients. The app and site ship in English and German.
Assumption: prices are euros per month, as in `founder/competitor-matrix.md`.
Not verified: I could not check subreddit or community activity or any platform's current self-promotion rules in this session. Each community below needs a rules read and a look at recent posts before you post.

## 1. Launch readiness

**Is the product enough?** Yes on features. The console covers chat, programmes, session review, nutrition targets, check-ins, photos and measurements. The gaps that matter are in `founder/competitor-matrix.md` (client billing, wearables, branded app). None of them stops a first coach with 3 to 10 clients who already take payment elsewhere.

**Is it ready to launch publicly?** No. These block a public launch and are all in your own docs:
- Impressum operator name and address are missing (`PRODUCT.md`). Required by §5 DDG for a German site.
- AGB, withdrawal notice and VAT handling for the Stripe trainer plans are unwritten (`docs/legal-compliance-eu-de.md`, P1).
- Web host and domain are undecided. The site points at `app.forgeform.com`, but `CLAUDE.md` says no deploy step exists.
- An iPhone app is not confirmed. The release workflow is Android only (`docs/android-release.md`). A coach whose clients are on iPhone cannot start.
- The Studio plan grants 100 seats in code and you said 200 (`PRODUCT.md`).

**Enough people to reach?** Yes. Online coaching is a crowded, English-led market (Trainerize, Everfit, TrueCoach, Hevy Coach, My PT Hub). The German-speaking niche is the part you can reach by hand: aim for 10 beta trainers, not thousands.

**Biggest risk:** launching with zero proof. Coaches switch tools only when someone they know already did. A public launch without 5 to 10 real trainers and two real quotes gets a click and no trial.

## 2. Pre-launch (3 to 4 weeks)

**Week 0 to 1: fix the blockers above.** Nothing else in this plan works until the Impressum and a reachable `app` domain exist.

**Audience: where coaches already gather.** Verify each before posting.
- Reddit: [r/PersonalTrainer](https://www.reddit.com/r/personaltrainer/), [r/OnlineFitnessCoaching](https://www.reddit.com/r/OnlineFitnessCoaching/). Read rules first; many ban promotion. Use them to ask and answer, not to pitch.
- Reddit, German: [r/Fitness_DE](https://www.reddit.com/r/Fitness_DE/) (exists in my knowledge; check it is active).
- LinkedIn: German "Personal Trainer" and "Online Coach" groups and hashtags. Search and join the active ones.
- Instagram and Facebook groups for German online coaches. Names are Not found; search "Online Coaching Community" and "Personal Trainer Deutschland" in Facebook and join the two with posts in the last week.

**Beta, not waitlist.** A waitlist has no reason to exist when the product already works. Offer 10 coaches a free Solo plan for 3 months, in return for a weekly 15-minute call and permission to quote them. That one offer produces testimonials, bugs and the missing proof.

**Five posts before launch**
1. LinkedIn: "How I stopped adding up check-ins by hand on Sunday night" (build-in-public, with the real check-in screenshot from `website/assets/shots`).
2. r/OnlineFitnessCoaching: a question post, "How do you collect weekly check-ins today?" Real question, no link. Use the answers as copy.
3. LinkedIn (German): same story in German.
4. A blog post on the site, "Weekly check-in template for online coaches (with the numbers pre-filled)". Targets search intent below.
5. Instagram Reel or LinkedIn video: 45-second screen recording of one check-in arriving filled in.

**Assets**
- Landing page: already built (`website/`, copy in `founder/landing-page.md`). Add a "Compare" page only after you have trialled the three closest rivals.
- Demo: a 60-second screen recording of the real console: a client logs a session and a meal, the check-in arrives, the coach replies. No voiceover needed, captions in EN and DE.
- Social proof: from the beta. Ask each coach one question after two weeks: "What did you stop doing by hand?" Use their words only with written permission. Until then, keep the placeholders from `founder/landing-page.md`.

## 3. Launch day: the three platforms that fit

**LinkedIn (primary).** Coaches are small business owners and the German market is on LinkedIn. Post Tuesday to Thursday around 8 to 9 am CET. Format: one story, one image (the pre-filled check-in), one link in the first comment. Tag the beta coaches who agreed.

**Reddit (secondary).** Post only where the rules allow it. Safer format: a "show your workflow" discussion or an AMA-style answer with a disclosed affiliation ("I built a tool for this"). Never post the same text in several subreddits on the same day.

**Product Hunt (optional).** It fits a product with a free tier and a clear demo, but coaches rarely browse it. Launch it for backlinks and a few early users, not as the main event. Tuesday to Thursday, 00:01 Pacific. Prepare the 60-second demo, three screenshots and a short first comment. A hunter is optional.

**Skipped:** Hacker News (wrong audience for a coaching tool, and Show HN wants something people can try without signing up) and X (little German coaching presence, estimate).

## 4. First 90 days

**Channel ranking (CAC figures are estimates)**

| # | Channel | Estimated CAC | Time to results | First action this week |
|---|---|---|---|---|
| 1 | Direct outreach to coaches (DM and email) | 0 cash, about 1 hour per trial | 1 to 2 weeks | List 50 German online coaches from Instagram; send 10 personal messages offering the beta |
| 2 | LinkedIn posts | 0 to 20 EUR | 3 to 6 weeks | Publish post 1 above |
| 3 | SEO content in German and English | 0 cash | 3 to 6 months | Write the check-in template post |
| 4 | Partnerships with coach educators and communities | 0 to 50 EUR | 4 to 8 weeks | Email 5 coach-education creators with a free Studio account |
| 5 | Small paid test (Meta or LinkedIn ads) | 40 to 150 EUR per trial, estimate | 4 weeks | Do not start until 10 trials and 2 quotes exist |

**Five content ideas, matched to search intent**
1. "Weekly check-in template for online coaches" (share on LinkedIn, turn into a downloadable PDF).
2. "Wöchentliches Check-in für Online Coaches" (German version, reuse as a LinkedIn post).
3. "Trainerize alternative for German coaches" (comparison page, only after you have tried it).
4. "How to track macros for a client without asking for screenshots" (reuse as a Reel).
5. "GDPR for personal trainers: what health data you may store" (build on `docs/legal-compliance-eu-de.md`, get a lawyer to review it first).

**Communities (3):** r/OnlineFitnessCoaching, r/PersonalTrainer, one German Facebook coaching group you verify as active.

**Partnerships (2):** a German personal-trainer education provider (B-lizenz and A-lizenz course schools are named in no source I have; search and pick one), and a nutrition coach community that sells to coaches.

**Product-specific growth tactic:** the invite code. Every coach invites clients. Make the client's first screen say "Your coach X uses ForgeForm" and let a happy client's trainer-friend sign up from the same screen. It costs nothing and uses the one loop you already have.

## 5. Metrics for the first 90 days (targets are estimates)

| Metric | Day 30 | Day 60 | Day 90 | Tool | If below target |
|---|---|---|---|---|---|
| Beta trainers actively using weekly | 5 | 8 | 10 | Your own database | Message each silent coach and ask why; fix the top blocker |
| Trainers who invited at least 1 client | 4 | 7 | 10 | Database | Look at the invite step in a screen share with the coach |
| Clients with 2+ weeks of logs | 15 | 40 | 80 | Database | The client side is the problem: shorten onboarding |
| Check-ins reviewed per week | 10 | 30 | 60 | Database | Coaches are not using the headline feature: ask why |
| Paid conversion after trial | n/a | 1 trainer | 3 trainers | Stripe | Ask the coaches who left what they use instead |

For a full metrics setup, run `/metrics-dashboard`.

## 6. Budget (0 to 500 EUR per month)

- Free: outreach, LinkedIn, Reddit, the blog, the beta.
- Pay for: a lawyer review of Impressum, AGB and privacy text (one-off, priced by the lawyer, Not found); a month of a screen recorder if you need one.
- Split of a 200 EUR month once the blockers are cleared: 100 for a lawyer or template service, 50 for a small LinkedIn ad test, 50 reserve.
- Best single spend under 200 EUR: the legal pages. It is the only spend that removes a launch blocker and doubles as a trust signal in a market that cares about GDPR.

Next skills that would use this: `/pricing-strategy` (the 59 per 10 clients plan versus the 25 competitors in the matrix), `/user-interviews` (script for the weekly beta call).
