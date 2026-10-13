<!-- /email-sequence · 2026-10-13 · input: (empty; onboarding for trainers and non-trainers, from founder/product-brief.md and founder/pricing-strategy.md) -->

# ForgeForm onboarding emails

Assumption: the goal is onboarding, because ForgeForm is about to get its first real users and has nobody to re-engage yet.
Assumption: there are two sequences, one for trainers and one for non-trainers (`founder/facts.md`). Coached clients get neither: their trainer onboards them, and an upgrade nudge would be wrong for someone who already has Pro.
Assumption: the copy is in English. Send each user the version in their app language, and translate the German versions before launch, keeping each subject under 50 characters after translation.
Assumption: the console has no public URL yet, so `[console URL]` is a placeholder until it's hosted.

## 1. Sequence strategy

| | Trainers | Non-trainers |
|---|---|---|
| Goal | Activate: first Active client, then convert at 3 clients | Activate: log a workout and a meal in week 1, then convert |
| Trigger | Trainer account registered | Trainee registered without an invite code |
| Length | 6 emails over 14 days | 5 emails over 14 days |
| Success metric | Trainer activation (Active client within 14 days) reaches 50% | Week-1 retention reaches 35% |

Measure each against a 10% holdout that gets no emails, because otherwise you can't tell the emails' effect from the product's. The targets come from `founder/metrics-dashboard.md`.

## 2. Trainer sequence

**T1: Welcome and first invite**
- **Send:** immediately
- **Subject:** "Your first client takes 2 minutes" / B: "Send your first invite"
- **Preview:** "Three seats are free. Here's how to fill the first one."

> Hi [first name],
>
> I'm [your first name], and I built ForgeForm. Thanks for signing up.
>
> The console starts being useful the moment your first client joins. Open Clients, tap Invite, and send the code by WhatsApp or text. Your client installs ForgeForm, enters the code, and appears on your roster.
>
> Your free plan covers 3 clients, with no card and no time limit.
>
> **[Invite your first client]** → [console URL]/clients
>
> If anything gets in the way, reply to this email. It comes straight to me.
>
> [Your first name]

**T2: Build once, assign many**
- **Send:** day 1
- **Subject:** "Write a programme once, not 10 times" / B: "Stop copying programmes"
- **Preview:** "Build it in your library, assign a copy to each client."

> Hi [first name],
>
> Most trainers rewrite the same programme for every client. In ForgeForm, you build it once in your Programme library and assign it to as many clients as you like. Each client gets their own copy, so you can adjust one person's week without touching anyone else's.
>
> **[Build your first programme]** → [console URL]/programmes
>
> P.S. Your clients see the programme in their app with your sets, reps and notes, and log against them.

**T3: Nutrition targets and the check-in**
- **Send:** day 3
- **Subject:** "See what your clients eat" / B: "Set your client's macros"
- **Preview:** "Their food log, measured against the targets you set."

> Hi [first name],
>
> Open a client and set their calorie and macro targets, with separate ones for rest days if you want them. Their app shows your targets, and you see each day's food log against them.
>
> On their check-in day, ForgeForm also fills in their week for you: sessions done, average calories, days on target and the weight trend. That's your Sunday spreadsheet, already done.
>
> **[Set targets for a client]** → [console URL]/clients
>
> [Your first name]

**T4: How another trainer uses it**
- **Send:** day 5
- **Subject:** "How [trainer name] runs [N] clients" / B: "[N] clients, no spreadsheet"
- **Preview:** "[One-line result, in the trainer's own words]."

> Hi [first name],
>
> [Trainer name] coaches [N] clients in [city]. Before ForgeForm, [what they did before, in their words].
>
> [Quote from a pilot trainer: hours saved per week, and the feature that saved them]
>
> **[See [trainer name]'s setup]** → [link to a short write-up or video]
>
> [Your first name]

Send T4 only once a real pilot trainer has given you a quote and permission to use it. Until then, skip it.

**T5a: Upgrade (has 3 Active clients)**
- **Send:** day 7, only if all 3 free seats are used
- **Subject:** "Your 4th client, and Pro for all of them" / B: "You've filled your free seats"
- **Preview:** "Solo is 10 clients, with ForgeForm Pro for each of them."

> Hi [first name],
>
> You've filled your 3 free seats. Solo gives you 10, and something no free plan does: ForgeForm Pro for you and every client, worth €4.89 a month each.
>
> Solo is €39 a month, or €390 a year. Founding trainers keep 25% off for as long as they stay.
>
> **[Start a 14-day trial]** → [console URL]/plan
>
> P.S. Nobody loses access if you stay on Free. You just can't add a 4th client.

**T5b: Need help? (no Active client yet)**
- **Send:** day 7, only if no client has joined
- **Subject:** "Can I set it up with you?" / B: "15 minutes to your first client"
- **Preview:** "I'll walk through it with you on a call, free."

> Hi [first name],
>
> No client has joined yet, which usually means something in the setup got in the way. I'd like to fix that.
>
> Pick 15 minutes and I'll set up your first client and programme with you on a screen share.
>
> **[Book 15 minutes]** → [booking link]
>
> [Your first name]

**T6: Recap and one question**
- **Send:** day 14
- **Subject:** "One question about your first 2 weeks" / B: "What almost stopped you?"
- **Preview:** "A one-line reply helps me more than a survey."

> Hi [first name],
>
> Two weeks in. One question: what almost stopped you from using ForgeForm, or what did stop you?
>
> Hit reply and tell me in a line. I read every answer, and the next release is built from them.
>
> **[Reply to this email]**
>
> [Your first name]

## 3. Non-trainer sequence

**N1: Welcome and first workout**
- **Send:** immediately
- **Subject:** "Log your first workout" / B: "Your first session, in 2 minutes"
- **Preview:** "Sets, reps and weight, saved even without signal."

> Hi [first name],
>
> I'm [your first name], and I built ForgeForm. Thanks for joining.
>
> Start with your next session: open Workouts, pick or build a routine, and log each set as you go. It saves on your phone first, so a gym with no signal doesn't lose anything.
>
> **[Open ForgeForm]** → app deep link to Workouts
>
> Reply if anything is confusing. It comes straight to me.

**N2: Add one meal**
- **Send:** day 1
- **Subject:** "Your training, next to your protein" / B: "Log one meal today"
- **Preview:** "One app for both, so you can see how they connect."

> Hi [first name],
>
> Log one meal today. That's all. ForgeForm puts your food next to your training, so you can see what you actually ate on the days your lifts went up, without a second app.
>
> **[Log a meal]** → app deep link to Food
>
> P.S. Save a meal you eat often as a template, and it's one tap next time.

**N3: Plan the week**
- **Send:** day 3, only if they have logged at least one workout
- **Subject:** "Plan your week in one go" / B: "Your next 4 sessions, set up"
- **Preview:** "Schedule a plan and the app tells you what's next."

> Hi [first name],
>
> Once you've logged a session, set up a plan. Choose your training days and the app puts the right workout on each one. You open it in the gym and start.
>
> **[Create a plan]** → app deep link to Plans

**N4: Pro trial (logged on 3 or more days)**
- **Send:** day 7, only if they logged on at least 3 days and haven't subscribed
- **Subject:** "Try Pro free for 14 days" / B: "See your all-time bests"
- **Preview:** "All-time history, personal bests, vitamins and minerals."

> Hi [first name],
>
> You've trained on [N] days this week. Pro adds what matters once it's a habit:
> - all-time history and personal bests for every exercise
> - unlimited plans and meal templates
> - vitamins and minerals
> - body measurements
>
> It's €39.99 a year, less than Hevy Pro and YAZIO Pro together, with 14 days free first.
>
> **[Start the free trial]** → app deep link to the paywall

**N5: One question**
- **Send:** day 14
- **Subject:** "What would make you open it daily?" / B: "One question, one line"
- **Preview:** "Your answer decides what I build next."

> Hi [first name],
>
> Two weeks in. What's the one thing that would make you open ForgeForm every day, or the thing that stops you?
>
> **[Reply to this email]**
>
> [Your first name]

## 4. Technical setup

- **Tool:**
  - Use [Brevo](https://www.brevo.com/pricing/). Its free plan sends 300 emails a day, with automations for up to 2,000 contacts ([Sender review, 2026](https://www.sender.net/reviews/brevo/pricing/free-plan)). That covers both sequences until you pass about 2,000 signups.
  - Check Brevo's data processing terms before sending health-related attributes.
  - Don't send these through the Gmail account the API uses for password resets. A personal Gmail sender has low daily limits, and a spam complaint there also blocks password-reset mail.
- **Segmentation:**
  - Account type (trainer, trainee, coached client)
  - App language
  - First workout logged, first meal logged, days logged in the last 7
  - Active client count
  - Licence tier
  - Pro status
  
  The API should send these to Brevo as events. Send nothing else: no weights, no foods, no measurements.
- **Unsubscribes and consent** (not legal advice; confirm with a lawyer):
  - In Germany, advertising email needs prior consent (§ 7 UWG), and a confirmation email is how you prove it ([SRD Rechtsanwälte](https://www.srd-rechtsanwaelte.de/blog/e-mail-marketing-einwilligung)).
  - T5a and N4 are advertising, so send them only to people who ticked an unchecked "tips and offers" box at signup and confirmed it.
  - The other emails explain the service the user signed up for.
  - Every email gets a one-click unsubscribe link and your postal address. The address also covers CAN-SPAM for any US users.
- **From name:** "[Your first name] from ForgeForm", replying to your own inbox. Every email asks for a reply, and replies to a person get written.

## 5. Targets

| Metric | Target | Source | Action if below |
|---|---|---|---|
| Open rate | 45% | [MailerLite 2025](https://www.mailerlite.com/blog/email-marketing-benchmarks): 43.46% average across campaigns | Test subject lines, check send time |
| Click rate | 5% | Estimate. Onboarding should beat MailerLite's 2.09% campaign average, because it's expected and personal | Simplify the call to action, shorten the email |
| Unsubscribe rate | under 0.3% per email | MailerLite 2025: 0.22% average | Check frequency, add value |
| Sequence completion | 85% reach the last email still subscribed | Estimate | Remove or rewrite weak emails |

Apple Mail Privacy Protection (2021) inflates open rates, so judge the sequences by clicks and by the success metrics in section 1.
