# Beta rehearsal checklist

One week, two people, production. **You** are the trainer, in the web console
(`app.forgeform.de`) on a laptop. **A helper** (partner, friend, family) is the
client, on their own phone. Use the app the way a real coach and client would:
at real times of day, not every step in one sitting.

The point is not to find every bug. It is to make sure the first real trainer
doesn't hit a wall you could have hit first. So fix only what **blocks** or
**confuses**. Everything else goes in the log at the bottom and waits.

## Before day 1

- [ ] Fresh accounts on production: one trainer account (account type Trainer at
      registration), one client account. Use real email addresses you can read.
      Don't reuse your developer accounts. They already have state a new user never has.
- [ ] Comp the trainer licence in the production DB: `Tier = Pro (2)`,
      `Status = Active (0)`, `SeatLimit` as you like. Then check that the plan screen
      shows Pro. This is the exact step you'll repeat for every beta trainer, so
      write down the SQL you used.
- [ ] Helper's phone: if it's **Android**, install from the Play Store (the public
      listing, not a debug build). If it's an **iPhone**, use the web app in Safari,
      and note anything that feels wrong for a phone.
- [ ] Decide the language: run the week in **German** (that's what your beta
      trainers will use). Switch to English for one day mid-week.

## Day 1: Sign-up and joining

Trainer (web console)
- [ ] Register as a trainer, confirm the email via the link, sign in.
- [ ] Empty roster: does the screen tell you what to do next?
- [ ] Set a profile picture.
- [ ] Create an invite, copy the **link** and send it to the helper over WhatsApp.

Client (phone)
- [ ] Tap the link in WhatsApp. Does it open the app (Android) or the web app (iPhone)?
      Is the code already filled in?
- [ ] Register through it: consent, minimum age, health-data consent. Is any of it
      confusing to someone who isn't you? Ask the helper, don't explain.
- [ ] Profile setup questionnaire. Then: does the helper land somewhere that makes sense?
- [ ] Allow notifications when asked (Android).

Both
- [ ] The client appears on the roster without a page reload.
- [ ] Each side can see the other's profile picture (or initials).

## Day 2: Programme

Trainer
- [ ] Build a programme in the library: 3 days, a few exercises each, sets and
      reps, one exercise of your own with a demo video.
- [ ] Assign it to the client with a **Cycle** schedule (e.g. push/rest/pull/rest/legs/rest/rest).
- [ ] Open the client's workouts in the Workout Builder and change one exercise.

Client
- [ ] The programme shows up on the Gym tab with the right days on the calendar.
- [ ] The trainer's edit arrives (pull to refresh, or reopen the app).
- [ ] The demo video plays.
- [ ] Rest days say "Rest day", not an empty workout.

## Day 3: Training

Client
- [ ] Do one real (or realistic) workout: weight, reps, RPE, skip one set, add a
      note to an exercise.
- [ ] Mid-workout: put the phone away for 10 minutes, come back. Still there?
- [ ] Finish it. Then log a second session **in airplane mode**, and turn the
      network back on an hour later.

Trainer
- [ ] Session Review shows both sessions on the **right day**, with the right sets,
      RPE and the note, with no duplicates.
- [ ] Attendance / adherence numbers on the roster and Client Detail look plausible.
- [ ] The console updated on its own while it was open (no reload).

## Day 4: Nutrition

Trainer
- [ ] Set calorie and macro targets, with a separate rest-day target.
- [ ] Build a meal in the console's meal library and send it to the client.

Client
- [ ] The Food tab shows the trainer's targets (rest-day ones on a rest day).
- [ ] Log a real day: barcode scan, search, a custom food, the trainer's meal, edit
      one amount with a decimal comma.

Trainer
- [ ] The Nutrition pane matches what the client logged, with no meal shown twice,
      and totals that add up. Check the 7-day trend.

## Day 5: Chat, check-in, progress

Both
- [ ] Chat: the first message from each side. Was there a key/security-code step?
      Did the helper understand it?
- [ ] Send a photo, a voice note, a document. A push arrives on the phone with the app closed.

Trainer
- [ ] Set the check-in day and add one question of your own.

Client
- [ ] The check-in reminder arrives. Fill in the check-in. Are the pre-filled
      numbers (sessions, average calories, weight trend) right?
- [ ] Log a weigh-in, a body measurement, a progress photo.

Trainer
- [ ] The check-in arrives in the inbox, the nav badge counts it, mark it reviewed.
- [ ] Weight, measurements and the photo are visible in Client Detail.

## Day 6: Second day of normal use, in English

- [ ] Switch both sides to English. Use it normally for a day: one workout, one day of food, a few messages.
- [ ] Note any label that's cut off, wrapped or untranslated (either language).
- [ ] Trainer: use the console at phone width once (narrow the browser to ~400 px).

## Day 7: The things that go wrong for real users

Client
- [ ] Sign out and back in. Everything still there, chat history readable?
- [ ] "Forgot password" from the login screen, the whole way through.
- [ ] Reinstall the app (Android) or open the web app in a second browser. Does everything come back?

Trainer
- [ ] Remove the client (it should ask for confirmation). The client keeps their own data and the trainer's targets go away.
- [ ] Re-invite and rejoin. Is the history still there?

Both
- [ ] **Ask the helper**: what was annoying, what was confusing, what did they skip? Write it down word for word.
- [ ] Last: delete the client account from the app. Then check the trainer side copes.

## Finding log

One line per finding, sorted by the triage rule:

| Day | Who | What happened | Kind | Fixed? |
|---|---|---|---|---|
| | | | **Blocker** (can't continue) · **Confusing** (got there, but stuck or guessed) · **Wish** (works, wants more) | |

- **Blocker**: fix before inviting any trainer.
- **Confusing**: fix before inviting any trainer if it's on Day 1 or 2 (sign-up, joining, first programme). That's where a real trainer quits. Otherwise fix it in the weekly batch.
- **Wish**: make it a GitHub issue and leave it. It waits for two trainers to ask independently.

**Done when:** a full week ran without a blocker, and Day 1–2 has no open
"Confusing". Then send the first DMs.
