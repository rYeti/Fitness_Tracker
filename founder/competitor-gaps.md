<!-- competitor gaps · 2026-10-06 · input: what is missing in the app to be competitively viable -->

# What's missing to compete

Compared on 6 October 2026: ForgeForm as the code stands, against what each competitor's own website lists. The competitor features come from their sites via web search, not from using their products.

## What ForgeForm already has

**Trainer Console:** a live roster with adherence and attendance, client detail, Session Review (sets, RPE, the client's notes), a Workout Builder with day tabs and per-set tables, nutrition with macros, a 7-day trend and per-client micronutrient pins, end-to-end encrypted chat with photos, video, voice notes and documents, and invites by code.

**Trainee app:** offline-first sync, supersets, a rest timer, personal bests, an adaptive calorie target, barcode scanning on Open Food Facts plus the German BLS database, meal templates, workout plans and scheduling, FitNotes and CSV import, and CSV export.

**Where it's ahead:** nutrition is included rather than sold as an add-on (Trainerize) or missing (Hevy Coach). The German food database with micronutrients, a chat that not even ForgeForm can read, and a trainee app clients keep after the coaching ends are all unusual.

## Gaps trainers will raise in the first demo

| # | Missing | Today | Competitors with it | Size (estimate) | When |
|---|---|---|---|---|---|
| 1 | Trainer sets calorie and macro targets | Nutrition is read-only for the trainer; the only write is which nutrients to pin (`PUT {clientId}/nutrient-pins`) | Nutrilize, Everfit, Trainerize | S | Before launch |
| 2 | Programme library: save once, assign to many | Templates are built-in and read-only (`GET api/WorkoutPlanTemplate`); every plan is built per client | Hevy Coach, Everfit, Nutrilize | M | Days 1 to 30 |
| 3 | Weekly check-in forms | None | Everfit, Trainerize, Nutrilize | M | Days 31 to 60 |
| 4 | Progress photos and body measurements | Weight only | Trainerize, Everfit, Hevy Coach | L | Days 61 to 90 |
| 5 | Exercise demonstrations | Text descriptions only | Hevy Coach (400+ videos), Nutrilize (1,000+ exercises), TrueCoach (3,000+) | M | After day 90 |
| 6 | iPhone app | Browser only | All of them | L | Decide in January |

Sizes: S is about a week, M two to three weeks, L a month or more, for one developer. They're estimates.

### 1. Trainer sets calorie and macro targets

The pitch is "training and nutrition in one place", but a trainer can only watch a client's food, not set what they should eat. Every nutrition-coaching competitor lets the coach set targets. The client's calorie goal already exists and syncs as part of their settings (which is why settings count as the `nutrition` data area), so most of the work is a console endpoint and field. The decision that needs care is what happens when the client edits the goal after the trainer set it: either the trainer's value wins while the relationship is active, or the last write wins and the console shows who changed it.

### 2. Programme library

A trainer with 20 clients won't rebuild the same plan twenty times. Hevy Coach keeps programmes in folders and assigns them "at scale"; Nutrilize lets a plan be shared as a template. This fits the existing rule in `docs/trainer-workout-builder.md`: a trainer's content is copied to a client, never referenced, because the client's app can only resolve what it owns. A library is a trainer-owned plan that gets copied on assign.

### 3. Weekly check-in forms

The weekly check-in (how was your week, sleep, stress, a photo) is the core habit of online coaching. Without a form inside ForgeForm, trainers keep running it in Google Forms or WhatsApp, and part of their day stays outside the product. Everfit and Nutrilize send them automatically.

### 4. Progress photos and body measurements

For weight-loss clients, before and after photos are the progress. The encrypted attachment storage built for chat (`docs/chat-attachments.md`) can be reused for photos. Measurements are a new synced table, which under `docs/sync-architecture.md` needs `UpdatedAt`, a tombstone on delete, a place in the changes feed, an apply method and a `DataAreas` row. That is why it's L.

### 5. Exercise demonstrations

Don't license a video library. Let trainers record and attach their own videos to an exercise: coaches prefer their own cues, and the attachment upload already exists. A library can come later if trainers ask for it.

### 6. iPhone app

Already the biggest launch risk in `founder/go-to-market.md`: about a third of a German coach's clients are on iPhone and can only use the browser.

## Worth adding after day 90

- **Meal plans.** Nutrilize ships 400+ recipes; Everfit builds meal plans from an intake form. A cheap first step: let the trainer push one of the trainee app's meal templates to a client.
- **Habits and daily tasks** (water, steps, sleep). Everfit and Trainerize both have them. There's no water tracking today.
- **Apple Health and Google Health Connect** for steps and sleep. Trainerize also syncs Garmin, Fitbit and Withings.
- **Automatic check-in reminders**, Everfit's Autoflow in miniature.

## Fine to skip for now

- **Taking payments for the trainer.** Real work and regulated, and German trainers often invoice by bank transfer. Revisit when Solo moves towards €79 (`founder/pricing-strategy.md`).
- **Branded app, booking, AI plan generation, group communities.** These belong to the Studio market or are separate products, and leaving them out is why ForgeForm prices below Nutrilize and Coachway.

## Sources

[Trainerize progress tracking](https://help.trainerize.com/hc/en-us/articles/360033938972-Tracking-and-Measuring-Client-Progress), [Trainerize integrations](https://www.trainerize.com/integrations/), [What is Trainerize](https://www.trainerize.com/blog/what-is-abc-trainerize/), [Everfit Autoflow](https://help.everfit.io/en/articles/3661707-autoflow-overview-how-to-automate-your-training-business), [Everfit nutrition](https://everfit.io/nutrition/), [Hevy Coach exercise library](https://hevycoach.com/features/video-exercise-library/), [Hevy Coach programme builder](https://hevycoach.com/features/workout-program-builder/), [Hevy Coach client tracker](https://hevycoach.com/features/client-tracker/), [Nutrilize](https://www.nutrilize.app/), [Nutrilize meal plans](https://help.nutrilize.app/de/articles/8838827-ernahrungsplan-erstellen-die-basics). All checked 6 October 2026.
