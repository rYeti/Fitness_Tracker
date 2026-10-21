<!-- /metrics-dashboard · 2026-10-21 · input: run every founder skill for ForgeForm; context from founder/ and the repo docs -->

# Metrics dashboard: ForgeForm Trainer Console

## 1. Stage

**Pre-launch, moving to post-launch (0 to 100 users).** There are no trainers, testers or waitlist yet (`founder/facts.md`). The product is built, so measure engagement from the first trainer onward. Validation questions are answered on calls, not in a dashboard.

## 2. The five metrics

**1. Activated trainers**
- Definition: trainers who reach 3 Active clients **and** 1 assigned programme within 14 days of registering.
- Current: 0. Calculate from `TrainerLicence` created dates, `TrainerClient` with Status Active, and plans with `assigned_by_trainer`.
- Target: 10 at day 30, 25 at day 60, 50 at day 90 (campaign target, 17 Jan 2027).
- Why: it's the one number that says a trainer moved their roster.
- If below: watch three trainers do it on a screen share and fix the step where they stop.

**2. Invite redemption rate**
- Definition: invites redeemed within 7 days ÷ invites created.
- Current: 0. Pending versus Active relationships.
- Target: 50% at day 30, 55% at day 60, 60% at day 90.
- Why: a trainer can't activate if clients don't join. It is also how you measure the iPhone gap.
- If below: ask trainers which clients didn't join and why. If it's iPhone, move iOS ahead of marketing.

**3. Weekly logging clients**
- Definition: invited clients who logged a session or a meal on 4 or more days in the last 7.
- Target: 60% of Active clients at every checkpoint.
- Why: without client logs the check-in is empty, and the trainer leaves.
- If below: check the client's first five minutes (install, consent, join, first log) and shorten it.

**4. Check-ins reviewed per active trainer per week**
- Definition: check-ins a trainer opened ÷ activated trainers.
- Target: 2 at day 30, 4 at day 60, 6 at day 90.
- Why: this is the differentiator. If trainers don't read check-ins, the positioning is wrong.
- If below: ask whether they still check in on WhatsApp, and why.

**5. Paid trainers and trial-to-paid**
- Definition: Stripe subscriptions active and paid, and trials that converted.
- Target: 0 at day 30 (paid plans aren't sellable before week 8), 3 at day 60, 12 at day 90; trial-to-paid 40% or more (the trial requires a card).
- Why: proves willingness to pay.
- If below: call every trainer who cancelled a trial in the first 48 hours after.

## 3. Metrics to ignore

| Metric | Why it feels important | Why it misleads | Track instead |
|---|---|---|---|
| Trainer signups | Goes up fast | A signup with no client is a visitor | Activated trainers |
| Total app installs | Big number | Clients install because they were told to | Weekly logging clients |
| Instagram followers | Social proof | Coaches follow anyone | Replies to DMs that become calls |
| Website visits | Easy to see | No conversion tracking by design (no trackers) | Registrations from each landing URL |
| Total clients | Grows with signups | Includes inactive and pending | Active relationships with logs |

## 4. Tracking setup

Deliberately, the app and console have no analytics SDK. That keeps the web bundle free of third-party requests and the site free of a cookie banner (`docs/legal-compliance-eu-de.md`). Read everything from your own database.

| Need | Tool | Cost | Setup time |
|---|---|---|---|
| Product analytics | SQL against the production Postgres (read-only user) | 0 | 2 hours |
| Revenue | Stripe dashboard | 0 | 0 |
| Feedback | Replies to email 6, plus a call log in a spreadsheet | 0 | 30 min |
| Dashboard | A Google Sheet filled weekly from the SQL, or Metabase self-hosted (pricing not checked this session) | 0 | 1 to 3 hours |

**Events to read from the data you already store:**

| Event | When it fires | What it tells you |
|---|---|---|
| trainer_registered | Licence row created | Top of funnel |
| invite_created | Pending relationship | Intent to bring a client |
| invite_redeemed | Relationship becomes Active | Loop works |
| programme_assigned | Plan with `assigned_by_trainer` | Trainer delivers value |
| targets_set | Trainer target columns written | Nutrition use |
| client_first_log | First session or meal from a client | Client activated |
| checkin_requested | Check-in request created | Uses the differentiator |
| checkin_submitted | Client submits | Client side works |
| checkin_reviewed | Trainer opens or marks it reviewed | Value delivered |
| chat_message_sent (count only; bodies are encrypted) | Message row | Moved off WhatsApp |
| trial_started | Stripe subscription trialing | Purchase intent |
| subscription_paid | Stripe invoice paid | Revenue |
| relationship_ended | Relationship removed | Churn signal |

**Attribution without trackers:**
- one landing URL per channel, counted in the host's server logs;
- an optional "How did you hear about us?" field at trainer registration.

## 5. Weekly review (Mondays, 15 minutes)

```
Week of: ___
Activated trainers: ___ (last week: ___, target: ___)
Invite redemption: ___% (target: ___%)
Weekly logging clients: ___% (target: 60%)
Check-ins reviewed per active trainer: ___ (target: ___)
Paid trainers / trial-to-paid: ___ / ___% (target: ___)

What worked: ___
What didn't: ___
One thing to try this week: ___
```

## 6. Investor-ready metrics

There is no raise planned that I know of (see `founder/fundraise-prep.md`). If one comes within 6 months, investors at pre-seed will ask for:
- activated trainers and their week-4 retention;
- clients per trainer;
- paid conversion;
- month-on-month growth in activated trainers.

Published benchmarks were not checked this session. Present early numbers as cohorts ("8 of the first 10 trainers still active at week 4"), never as cumulative totals.
