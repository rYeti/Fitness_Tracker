<!-- /metrics-dashboard · 2026-10-13 · input: (empty; product from the repo, prices from founder/pricing-strategy.md) -->

# ForgeForm metrics dashboard

Assumption: releases go to the Play internal track and the web console has no public host yet (`CLAUDE.md`), so you have no more than a few dozen real users. If you already have more than 100, the metrics still hold and only the targets move up.
Assumption: no current numbers were given. Every "current" value below is a query to run, not a figure.
Assumption: targets come from the €70 blended ARPU in `founder/pricing-strategy.md`. Treat them as starting targets and reset them after week 4.

## 1. Stage

**Post-launch, 0 to 100 users. The focus is engagement.** ForgeForm has two sides, and both have to work: a trainer gets value only once a client is logging. So four metrics measure engagement and one measures revenue, because the pricing is about to go live and needs testing.

## 2. The five metrics

**1. Weekly active loggers**
- Definition: distinct users who completed a workout (`ScheduledWorkouts.IsCompleted`) or logged a meal (`Meals`) in the last 7 days.
- Current: `[count from the query]`
- Targets: 25 at 30 days, 50 at 60 days, 100 at 90 days.
- Why: logging is the core action. An install that never logs is not a user.
- If below: open the sync error logs for that week first. A phone that can't push looks exactly like a user who stopped (`docs/mobile-data-usage.md`). If sync is clean, interview 3 users who logged once and stopped.

**2. Week-1 retention**
- Definition: % of users registered in week W (`Users.Created`) who log a workout or meal on days 7 to 13 after signing up.
- Current: `[run per signup week]`
- Targets: 25% at 30 days, 30% at 60 days, 35% at 90 days. These are estimates; no published benchmark for this exact definition was found.
- Why: it tells you whether to work on first-run onboarding or on getting more signups.
- If below: watch 3 new users set up the app on a screen share. Fix the first screen where they stall before you spend anything on acquisition.

**3. Trainer activation rate**
- Definition: % of new trainer accounts (`TrainerLicences.CreatedAt`) with at least 1 Active client (`TrainerClients.AcceptedAt`) within 14 days.
- Current: `[run per signup week]`
- Targets: 30% at 30 days, 40% at 60 days, 50% at 90 days.
- Why: the console is empty until a client accepts. This metric decides whether the invite flow needs work before marketing does.
- If below: count invites minted but never redeemed. If trainers mint codes and clients don't redeem them, fix the client's install-and-redeem steps. If trainers don't mint codes at all, fix the console's empty state.

**4. Seat-limit conversion**
- Definition: % of Free trainers who reached 3 Active clients and started a paid licence or trial within 30 days.
- Current: `[run monthly]`
- Targets: 15% at 30 days, 20% at 60 days, 25% at 90 days.
- Why: this tests the price ladder in `founder/pricing-strategy.md` at the moment it matters. A trainer at the limit has a real 4th client waiting.
- If below: email each of those trainers and ask what stopped them. If two or more say price, try the founding coupon earlier. If they say the card-required trial, show the cost per client on the plan screen before asking for the card.

**5. MRR**
- Definition: sum of active Stripe trainer subscriptions (annual divided by 12) plus RevenueCat consumer Pro net revenue, monthly.
- Current: `[Stripe + RevenueCat dashboards]`
- Targets: €140 at 30 days, €350 at 60 days, €700 at 90 days. That's 2, 5 and 10 paying trainers at €70.
- Why: it's the only metric that shows whether the other four turn into a business.
- If below while metrics 3 and 4 are on target: the problem is volume, not product. Go back to acquiring trainers (`/go-to-market`).

## 3. Metrics to ignore

| Metric | Why it feels important | Why it misleads | Track instead |
|---|---|---|---|
| Total registrations (`Users`) | It only goes up | Counts people who opened the app once a month ago | Weekly active loggers |
| Play installs | It's the store's headline number | Internal-track testers and reinstalls inflate it | Week-1 retention |
| Invite codes minted | It looks like trainer growth | A pending code is a seat, not a client. Codes expire unredeemed | Trainer activation rate |
| Chat messages sent | It feels like engagement | One busy trainer and client pair can make up most of the volume | % of Active clients who logged this week |
| Total workouts ever logged | Big and cumulative | Hides a week when nobody logged | Weekly active loggers |

## 4. Tracking setup

**Don't add an analytics SDK yet.** Food logs, body measurements and progress photos are health data, which the GDPR treats as a special category. A third-party SDK sending events about them needs consent and a data processing agreement. Every metric above can already be read from tables your API writes, in your own Postgres.

| Need | Tool | Cost | Setup time |
|---|---|---|---|
| Product analytics | SQL against your production Postgres, through a read-only user | €0 | 2 hours to write the five queries |
| Revenue tracking | Stripe dashboard for trainers. [RevenueCat](https://www.revenuecat.com/pricing) for consumer Pro: free up to $2,500 monthly tracked revenue, then 1% ([dodopayments, Sept 2026](https://dodopayments.com/blogs/revenuecat-alternatives/)) | €0 at this stage | Already set up |
| User feedback | [Tally](https://tally.so/pricing): free plan with unlimited forms and responses under fair use ([Tally](https://tally.so/help/tally-a-free-typeform-alternative)) | €0 | 30 minutes |
| Dashboard | [Metabase Open Source](https://www.metabase.com/pricing), free to self-host ([Metabase pricing reference](https://www.metabase.com/pricing.md)). Or a Google Sheet you paste the five numbers into each week | €0, plus a small VM for Metabase | 1 hour (sheet) or half a day (Metabase) |

Start with the sheet. Move to Metabase when pasting takes more than 10 minutes.

These tables hold current state, not history. A deleted meal is gone, and `UpdatedAt` moves on every edit. That's why the sheet's weekly snapshot is your history.

**Events to track**, all from rows the API already writes:

| Event | Fires when | Tells you |
|---|---|---|
| `user_registered` | `Users.Created` | Top of the funnel |
| `trainer_registered` | `TrainerLicences.CreatedAt` | Trainer acquisition |
| `invite_created` | `TrainerClients` row, Pending | A trainer tried to bring a client |
| `invite_accepted` | `TrainerClients.AcceptedAt` | Trainer activation |
| `plan_assigned` | `WorkoutPlans.AssignedByTrainerId` set | A trainer is coaching in the app, not only chatting |
| `workout_completed` | `ScheduledWorkouts.IsCompleted` | Core action, training side |
| `meal_logged` | `Meals` row | Core action, nutrition side |
| `weight_logged` | `WeightTrackings` row | Progress habit |
| `check_in_submitted` | `WeeklyCheckIns.SubmittedAt` | The client is keeping the coaching loop going |
| `check_in_reviewed` | `WeeklyCheckIns.ReviewedAt` | The trainer is keeping it going |
| `chat_message_sent` | `ChatMessages.SentAt`, split by sender | Who drives the relationship. Count only: bodies are encrypted |
| `app_session` | `RefreshTokens.CreatedAt` | Rough "opened the app" signal without an SDK |
| `licence_upgraded` | `TrainerLicences.Tier` leaves Free | Paid trainer conversion |
| `consumer_pro_started` | `RevenueCatSubscriptions` row | Consumer revenue |

## 5. Weekly review template

```
Week of: ___
Weekly active loggers: ___ (last week: ___)
Week-1 retention (signups from 2 weeks ago): ___% (target: ___%)
Trainer activation (trainers from 3 weeks ago): ___% (target: ___%)
Seat-limit conversion (rolling 30 days): ___% (target: ___%)
MRR: €___ (target: €___)

What worked: ___
What didn't: ___
One thing to try this week: ___
```

Run the five saved queries, paste the results and write three lines. That takes about 10 minutes.

## 6. Investor-ready metrics

`founder/facts.md` doesn't say whether you plan to raise. If you do within 6 months, investors at this stage will ask for:

- **Retention by signup cohort.** A flat curve after week 4 matters more than its level.
- **Trial-to-paid conversion.** For consumer Pro, Adapty reports 35.0% for Health & Fitness against a 25.6% all-category average ([Adapty, State of In-App Subscriptions 2026](https://adapty.io/state-of-in-app-subscriptions/)).
- **Annual vs. monthly mix.** RevenueCat's report, as summarised by SaaStr, gives first-year churn of 48% for annual subscribers against 79% for monthly ([SaaStr](https://saastr.com/the-top-10-learnings-from-revenuecats-state-of-subscription-apps-how-115000-mobile-apps-deliver-16b-in-revenue-whats-working-whats-quietly-killing-growth); check the year on [RevenueCat's report](https://www.revenuecat.com/state-of-subscription-apps)). Health & Fitness is the one category where annual plans are most of the sales, at 60.6% (Adapty, same report).
- **Clients per paying trainer.** This is your own metric. It shows the two-sided loop, and no benchmark exists for it.

**Presenting numbers that aren't good yet:** show the real cohort table, name the one change you made, and show the cohort after it. A small number with a visible fix is believable. A rounded-up number found in diligence ends the conversation.
