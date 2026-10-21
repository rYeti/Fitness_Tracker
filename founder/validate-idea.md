<!-- /validate-idea · 2026-10-21 · input: run every founder skill for ForgeForm; context from founder/ and the repo docs -->

# Validate the idea: ForgeForm Trainer Console

Assumption: the idea is "a coaching workspace for personal trainers in Germany and DACH, fed by a tracking app their clients already log in", as described in `PRODUCT.md` and `founder/landing-page.md`.
Assumption: the founder is one developer who built the app and API alone (the repo's history and `CLAUDE.md` show one owner). Coaching experience and network are unknown.

## 1. The 30-second assessment

The problem is real and already proven by paying customers: Trainerize, TrueCoach, Everfit, Hevy Coach and My PT Hub all charge coaches monthly for roughly this job (`founder/competitor-matrix.md`). ForgeForm is not a solution looking for a problem. It is a late entrant into a crowded category. It can win only with a narrow wedge: German-speaking coaches, GDPR handled properly, and check-ins that fill themselves in.

## 2. The five fatal questions

**Q1: Who is the customer, and would they pay today?**
An independent PT in Germany with 5 to 30 clients, coaching in person and online, who runs the week on WhatsApp, a spreadsheet and a separate nutrition app. They already pay for software when it saves admin time. The competitor ladder shows the going rate: reported $25 to $70 a month for 10 to 20 clients (Hevy Coach, TrueCoach). ForgeForm's Solo plan is 59 for 10 clients. Estimate: willingness to pay is 25 to 60 EUR a month at 10 clients, because that is what rivals charge and a PT bills one client about that much for a single session (estimate, not sourced). Answer: yes, they pay today, but they are paying someone else.

**Q2: Why hasn't someone built this already?**
Someone has, several times:
- [Trainerize](https://www.fitbudd.com/insights/trainerize-pricing-explained-what-it-actually-costs-trainers-in-2026-vs-better-alternatives): the broadest feature set.
- [Everfit](https://www.quickcoach.fit/everfit-pricing-2026.html): free up to 5 clients, with paid add-ons.
- [Hevy Coach](https://coachway.io/articles/hevy-coach-review): built on a lifting tracker, no nutrition.
- [TrueCoach](https://www.quickcoach.fit/truecoach-pricing-2026.html): simple workout delivery.

They succeeded in English-speaking markets. What could be different now for Germany:
- None of them advertise a German interface or GDPR posture (Unknown in the matrix, so verify).
- German consumer and data law is strict enough that a native product has an edge (`docs/legal-compliance-eu-de.md`).
- ForgeForm's check-in is computed from logged data rather than self-reported.

**Q3: Distribution advantage?**
There is a built-in loop: every trainer invites 3 to 30 clients, who install the app. That loop brings in trainees, not trainers. The first 100 trainers will come from manual outreach: Instagram DMs, PT groups, certification schools (campaign brief "Coach ohne Chaos"). That is slow, but it costs nothing. One weakness: the app is Android only, so the loop breaks on every iPhone client.

**Q4: Big business or feature?**
It is a product, not a feature, but the category ceiling is modest per customer. Estimate for 1M EUR ARR at a blended 90 EUR a month per trainer:
1,000,000 / (90 × 12) = about 926 paying trainers.
That is plausible across DACH only if a meaningful share of independent PTs pay for software. The number of PTs in DACH is Not found. Run that count before believing any ceiling.

**Q5: Can the founder build it?**
Already built: the console, sync, encrypted chat, nutrition targets, check-ins, Stripe licensing and the legal work. The hard part ahead is not technical:
- selling to coaches;
- an iOS release (needs a Mac and App Store work);
- the legal operator decision.

The first-hire problem is go-to-market, not engineering.

## 3. Idea scorecard

| Dimension | Score | Notes |
|---|---|---|
| Problem severity | 4 | Weekly check-ins and scattered logs cost coaches hours. Rivals prove it. |
| Market size | 3 | DACH only at first; PT count Not found |
| Willingness to pay | 4 | Coaches already pay $25 to $165 a month to rivals |
| Competition gap | 2 | Crowded; the gap is language, GDPR and pre-filled check-ins only |
| Distribution | 3 | Trainer to client loop exists, but trainers themselves come by hand |
| Timing | 3 | January intake is a real yearly moment; nothing structural changed |
| Founder fit | ? | Strong builder. Coaching network and sales experience unknown |
| **Total** | **19/30 + ?** | With founder fit at 3, total 22/35: promising, with gaps |

The weakest dimension is the competition gap. Fix it by owning one segment completely before widening.

## 4. Validation experiments (the product exists, so these test demand, not code)

**1. Will German PTs switch for pre-filled check-ins?**
- How: DM 50 PTs on Instagram with one screenshot of a filled check-in and the line "Want this for your clients? Free for 3, I set it up with you."
- Success: 10 reply yes and 5 complete a 20-minute onboarding call.
- Cost: 0 EUR, 2 weeks.

**2. Do trainers activate, or only sign up?**
- How: for the first 10 trainers, track whether each has 3 Active clients and 1 assigned programme within 14 days.
- Success: 6 of 10.
- Cost: 0 EUR, 2 weeks after signup.

**3. Is the iPhone gap a dealbreaker?**
- How: on each onboarding call, ask "How many of your clients use an iPhone?" and log the share.
- Success (iOS can wait): a median under 40%.
- If the median is over 60%, iOS goes before any marketing spend.
- Cost: 0 EUR.

## 5. The honest verdict

**Build it, narrowly.** The product is already ahead of the market's basic needs. What it lacks is proof. The single most important thing this week: send 10 personal messages to German PTs and book 3 onboarding calls. Everything else in this document set waits on what those calls say.

Also answer the founder-fit question: do you coach, or know coaches? A founder with ten trainer friends scores 5 here. A founder with none needs a coach as a partner or advisor before the campaign starts.
