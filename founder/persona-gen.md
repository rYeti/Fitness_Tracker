<!-- /persona-gen · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Personas: ForgeForm

These personas are hypotheses until interviews confirm them (`founder/user-interviews.md`). Names and details are invented.

There are two buyers:
- **Jana**, the trainer, buys the console.
- **Lukas**, the solo user, buys ForgeForm Pro in the app.

**Markus** is the online coach a competitor already serves. A studio owner was a fourth candidate. She is dropped for now, because the console has no multi-trainer account.

## Persona 1: Jana Keller, independent hybrid PT (primary, trainers)

**Identity:**
- 31, Cologne, self-employed PT with a B licence.
- 18 clients: 10 in person, 8 online.
- Income about 40,000 to 55,000 EUR a year (estimate).

**Day in the life:**
- Coaches from 6:30.
- Writes plans in Google Sheets at lunch and answers WhatsApp voice notes between sessions.
- Screenshots of clients' MyFitnessPal diaries arrive in the evening.
- Sunday night is check-ins, added up by hand.

**Goals:**
- Fully booked for the January intake.
- Look more professional than a PDF and a chat.
- Motivation: every admin hour is an hour she can't bill.

**Pain points:**
- "Sunday night is check-in night. It eats three hours."
- "Half my clients forget to send their food diary, so I'm coaching blind."
- "I rewrite the same 4-day split for every new client."

**Workarounds:**
- WhatsApp for chat and check-ins: about 3 hours a week (10 minutes × 18 clients).
- Google Sheets for plans: about 2 hours a week.
- Diary screenshots: about 1 hour a week.

All three are estimates.

**Decision:**
- Discovers tools through trainers she follows on Instagram, her certification school and German PT Facebook groups.
- Tries a free plan after a peer recommends it.
- Pays once her Sunday visibly shrinks.
- Decides alone.

**Fit:** urgency 5 · willingness to pay 4 · reachability 4. **Primary for the console.**

## Persona 2: Lukas Hoffmann, solo lifter who counts calories (primary, solo users)

**Identity:**
- 27, Hamburg, junior software tester.
- Trains 4 times a week at a budget gym chain, without a coach.
- Income about 45,000 EUR a year (estimate).

**Day in the life:**
- Logs breakfast by scanning the yoghurt's barcode in a calorie app before work.
- At the gym after work, logs sets in a separate lifting app.
- On Sundays he compares his weight trend in one app with his bench press in the other.
- He paid for one of the two apps and resents paying for both.

**Goals:**
- Cut from 84 to 78 kg by summer without losing strength.
- Secondary: understand whether his calories are actually working.
- Motivation: personal progress, and data he can trust.

**Pain points:**
- "My calories are in one app and my lifts in another, and neither knows about the other."
- "The barcode scanner is behind a paywall in the big app."
- "I don't know my real maintenance calories. The formula's guess was off."

(ForgeForm answers the German-food part of this with 7,140 BLS foods in German. The invented weight card that greeted him in October is fixed: a new account now shows nothing until his first weigh-in. If Lukas has an iPhone, his only route today is the web app, and the rerun found it can't keep his data (W1 in `founder/feature-check.md`). He would see an empty diary after his first reload and leave without saying why.)

**Workarounds:**
- A calorie-counting app (free tier with ads, or about 40 to 80 EUR a year).
- A lifting app (free, or about 25 to 30 USD a year).
- Comparing the two by hand: about 30 minutes a week (estimate).

**Decision:**
- Discovers apps through Play Store search ("Kalorienzähler", "Trainingsplan App"), Reddit fitness threads, YouTube lifters and friends at the gym.
- Tries one if it imports his history and the free tier works without nagging.
- Pays when his history grows past what the free tier shows (90 days), or when he wants his personal bests per plan.
- Decides alone. Price-sensitive: compares the yearly price.

**Fit:** urgency 2 · willingness to pay 3 · reachability 2 (store search only). **Primary for the app.** Note: Lukas becomes a coached client the day a trainer invites him, and his history comes with him.

## Persona 3: Markus Brandt, online-only nutrition coach (secondary, trainers)

**Identity:**
- 36, Munich, online coach.
- 35 clients across Germany and Austria.
- Income about 60,000 to 80,000 EUR a year (estimate).

**Day in the life:**
- Answers messages from 8:00 and records Reels at noon.
- Adjusts macros for clients who stalled in the afternoon.
- Pays for a US coaching tool, but his clients complain that it's English only.

**Goals:**
- Grow from 35 to 50 clients without hiring.
- Reduce churn after month 3.
- Motivation: building a brand.

**Pain points:**
- "My clients don't understand the English app, so they stop logging."
- "Separate rest-day macros are a spreadsheet job."
- "I can't tell who's slipping until they ghost me."

**Workarounds:**
- A US coaching tool at about 70 to 120 USD a month, plus a meal-plan add-on.
- About 4 hours a week lost to translating and to client churn (estimate).

**Decision:**
- Compares tools on YouTube and in "Alternative" articles.
- Switches only with a migration path and a side-by-side trial.
- Buys the Pro plan (30 seats).

**Fit:** urgency 3 · willingness to pay 5 · reachability 3. **Secondary.**

## Persona priority matrix

| Persona | Urgency | Willingness to pay | Reachability | Priority |
|---|---|---|---|---|
| Jana, hybrid PT | 5 | 4 | 4 | Primary (console) |
| Lukas, solo lifter | 2 | 3 | 2 | Primary (app), funded by the trainer loop |
| Markus, online coach | 3 | 5 | 3 | Secondary |

**Build for Jana first.** Each Jana brings 10 to 30 people who behave like Lukas but arrive with a reason to log. Build the solo app for Lukas second:
- make the free tier good enough to keep him;
- make the 90-day history limit the honest reason to upgrade.
