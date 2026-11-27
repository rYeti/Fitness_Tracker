<!-- /user-interviews · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# User interviews: trainers and solo users

There are two scripts with the same structure. Run each interview before showing anything.

## 1. Interview objectives

| # | Hypothesis | Confirmed if | Rejected if |
|---|---|---|---|
| T1 | Check-ins cost PTs 2+ hours a week | They describe last week's check-ins with a time | Under 30 minutes, or no check-ins |
| T2 | PTs coach blind on nutrition | They name a client they coached blind this month | They already get reliable logs |
| T3 | Clients accept Android or, on an iPhone, a web app on the Home Screen | Under 40% of clients on iPhone, or iPhone clients still log in week 2 | Over 60% on iPhone and they won't use a web app |
| S1 | Solo lifters split training and food across two apps and dislike it | They name both apps and a moment the split annoyed them | They use one app, or don't track food |
| S2 | Seeing progress past 90 days is worth paying for | They've paid for an app to keep their history or charts | They've never paid for a fitness app |
| S3 | They'd switch if their history came with them | They ask about importing (FitNotes, Strong, Hevy CSV) | History doesn't matter to them |

## 2. Screening

**Trainers**
- **Must have:**
  - self-employed PT in DACH;
  - 5 to 30 clients;
  - some remote coaching.
- **Nice to have:**
  - coaches nutrition;
  - has used a coaching app.
- **Exclude:**
  - friends;
  - group-class-only trainers;
  - competitor staff.
- **Where to find them:**
  - Instagram city tags (#personaltrainerköln);
  - PT Facebook groups;
  - certification alumni groups.
- **Incentive:** 12 months of Solo at the founding price, or a 30 EUR voucher.

**Solo users**
- **Must have:**
  - trains 3+ times a week without a coach;
  - has tracked calories or workouts in an app in the last 3 months;
  - lives in DACH.
- **Nice to have:**
  - pays for a fitness app now;
  - uses Android.
- **Exclude:**
  - people coached by a PT (that's the trainer study);
  - friends;
  - people who work in fitness tech.
- **Where to find them:**
  - your own Play Store installs (an in-app "Talk to the founder for 20 minutes" link);
  - German fitness subreddits (rules checked first);
  - gym notice boards.
- **Incentive:** 12 months of Pro free.

## 3. Scripts (25 minutes)

**Opening (2 min, both)**
"Thanks for your time. I'm building fitness software and I want to understand how you do things today. For 20 minutes I won't show you anything. Critical answers help me most. May I record this? It stays with me and is deleted once written up."

### Trainers

**Warm-up (3 min)**
- "How did you get into personal training?"
- "Who are your clients right now? How many, and how do you work with them?"

**Problem (10 min)**
1. "Tell me about the last time you did client check-ins. Step by step." Follow up: "How long? Worst part?"
2. "How do you know a client trained last week?" Follow up: "When did you last find out they hadn't?"
3. "What do you know about what they ate last week? Where does it come from?"
4. "Walk me through building the last new client's plan." Follow up: "How much was copied?"
5. "What do you pay for to run your coaching?" Follow up: "Ever cancelled one? Why?"
6. "Roughly how many clients use an iPhone?"

**Solution (5 min)**
- "If you could change one thing about your week, what would it be?"
- "What have you tried?"
- "What would a tool need for you to move every client to it?"
- "What would make you refuse it, even free?"

**Reaction (5 min)**
Say: "Your clients log training and meals in the ForgeForm app; you see it in a browser console. The weekly check-in arrives already filled in from what they logged."
- "First reaction?"
- "Which client would you try it with first?"
- "What would stop you next week?"
- "What would you expect it to cost?"

### Solo users

**Warm-up (3 min)**
- "How long have you been training, and what's your goal right now?"
- "Walk me through a normal training day, from breakfast to bed."

**Problem (10 min)**
1. "Which apps did you open yesterday for training or food? Show me." Follow up: "Why that one?"
2. "Tell me about the last time you checked whether your diet was working. What did you look at?"
3. "Have you ever switched fitness apps? What made you leave the old one?"
4. "What have you paid for in fitness apps? Tell me about the last time you paid." Follow up: "What made it worth it, or not?"
5. "Tell me about the last time you lost data or history in an app."
6. "How did you find the app you use now?"

**Solution (5 min)**
- "If one app replaced what you use now, what would it have to do on day one?"
- "What would make you delete it in the first week?"
- "What would you never pay for?"

**Reaction (5 min)**
Say: "ForgeForm is one app for lifting and food: workouts, a barcode scanner and progress charts together. It's in German and has no ads."
- "First reaction?"
- "What would you move into it first, and what would you keep in the old app?"
- "What would make you pay?"
- "What would you expect a year to cost?"

**Closing (2 min, both)**
- "Who else trains or coaches like you? Would you introduce me?"
- Commitment test:
  - trainer: "Would you invite one client this week if I set it up with you?"
  - solo user: "Would you log your next three workouts and meals in it and tell me what broke?"
- "Thank you. I'll send you a summary today."

## 3b. Usability tasks (5 minutes, after the interview, solo users)

In October the path to adding exercises was hidden under More Options; tapping a plan now opens its editor. Check that the fix works for real people. Watch, don't help:
1. "Create a plan with three training days and a rest day."
2. "Add squats with three sets to the first day."
3. "Log today's workout."

Note:
- where they hesitate;
- whether they tap the plan to edit it, or look elsewhere;
- for anyone on an iPhone: run the tasks in Safari only once W1 is fixed (`founder/feature-check.md`), then ask them to reload and check the plan is still there;
- how long task 2 takes. Over 2 minutes is a fail.

## 4. Analysis

Fill one row per interview:

| # | Side | Key number (check-in hours / apps used) | Pain example | Pays today (EUR) | iPhone? | Unprompted asks | Committed? |
|---|---|---|---|---|---|---|---|
| 1 | | | | | | | |

- **Pattern:** the same answer from 3 of 8, unprompted. One loud request is noise until it's repeated.

**Decide after 8 per side:**

| Side | Build | Pivot | Stop |
|---|---|---|---|
| Trainers | 5 of 8 spend 2+ h and 4 commit | Lead with nutrition if that hurts more | Fewer than 2 commit |
| Solo | 5 of 8 use two apps and 3 commit to a week of logging | Lead with the free barcode scan if nutrition alone draws them | Fewer than 2 of 8 would move, or none pays for any fitness app. Then keep the app as the trainers' client app only |

## 5. Red flags

**Polite:**
- "Sounds great" with no reason;
- "I'd definitely use it";
- designing features for you;
- can't recall the last time they had the problem.

**Real:**
- specific, emotional detail;
- money or hours already spent;
- "When can I start?";
- an introduction offered unasked;
- a solo user who asks "can I import my Strong history?"
