<!-- /email-sequence · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Onboarding email sequences: trainers and solo users

There are two sequences. Write them in English here, and send them in the account's language (German for German accounts), properly translated.

**Blocker:** October's D1 and D2 are fixed. The rerun found W1 (`founder/feature-check.md`): in a browser, nothing saves and synced history never appears. Send S1 to S3 only to Android users until it is fixed. T1's invite link opens the web app on an iPhone, so hold T1 for trainers whose clients use iPhones.

**Blocker:** transactional email still goes out through the Gmail API (`GmailApiEmailService`), now including the address confirmation every new account gets. Move to a provider on `forgeform.de` before sending either sequence.

## 1. Strategy

| | Trainers | Solo users |
|---|---|---|
| Goal | Activate: 3 Active clients and 1 assigned programme in 14 days | Retain into week 2, then convert to Pro |
| Trigger | Registration as "Coaching clients" | Registration as "For myself" |
| Length | 5 emails, 14 days | 5 emails, 21 days |
| Skip rule | An email skips itself once its step is done | Same; stop entirely once Pro starts |
| Success | 60% activated by day 14 | 30% logging in week 2; 4% of installs start a trial (estimate) |

The flows follow `founder/mvp-scope.md`:
- **Trainers:** invite, programme, targets, check-in, upgrade.
- **Solo users:** first log, first scan, progress screen, history limit, trial.

## 2. Trainer sequence

**T1. Welcome and first invite** (immediately)
- Subject: Your console is ready. Invite one client · A/B: Start with one client today
- Preview: It takes about 3 minutes on their side.

> Hi [First name], I'm [Your first name], I built ForgeForm. One thing for today: invite a client you'll see this week. Tap Invite, then Copy link, and send it. It opens their app with the code filled in, and they appear on your dashboard. If they already use ForgeForm, their history comes with them.
>
> **[Invite a client]**
>
> P.S. Reply to this email. It comes straight to me.

**T2. Assign a programme** (day 1, once a client has joined)
- Subject: Give your client a plan in 60 seconds · A/B: Build once, assign to every client
- Preview: Your library saves the copy and paste.

> Build the programme you write most often in Library, then assign it. Each client gets their own copy, so you can change theirs without touching the library. Next client: one tap.
>
> **[Open Library]**

**T3. Set nutrition targets** (day 3)
- Subject: Set their calories, rest days too · A/B: Nutrition without a second app
- Preview: Targets show in your client's Food tab.

> Set calorie and macro targets per client, with separate rest-day targets if you want them. They show in the client's own app, and you see their diary and how often they hit protein. No screenshots.
>
> **[Set targets]**

**T4. The check-in** (day 5)
- Subject: Your first check-in fills itself in · A/B: What Sunday night could look like
- Preview: Sessions, calories, weight. Already done.

> Pick a check-in day for your client, and your own questions if you like. When they submit, sessions, average calories, days on target and weight trend are already there. You read their answers and reply.
>
> `[Quote from a founding trainer: check-in time before and after]`
>
> **[Request a check-in]**

**T5. Help or upgrade** (day 7; two versions)
- Subject: Stuck anywhere? 15 minutes with me / Your 4th client needs Solo
- Preview: I'll set it up with you.

> *Under 3 clients:* If something got in the way, book 15 minutes and we'll invite the rest together.
>
> *At 3 clients:* Solo covers 10 clients, includes Pro for every one of them, and starts with a 14-day trial. The price is on the plan page.
>
> **[Book 15 minutes] / [See plans]**

## 3. Solo user sequence

**S1. Welcome and first workout** (immediately)
- Subject: Log your first workout today · A/B: Your first set takes 10 seconds
- Preview: Pick a plan or start empty.

> Hi [First name], I'm [Your first name], I built ForgeForm. It does one thing the big apps split in two: your training and your food in one place. Start with today's workout: open Gym, create a plan, tap it to add exercises, and log your first set.
>
> **[Open Gym]**
>
> P.S. Coming from FitNotes? You can import your history from your workout plans under Import Options.

**S2. First scan** (day 1, if no food logged)
- Subject: Scan your next meal, it's free · A/B: The barcode scanner is free here
- Preview: No paywall, no ads.

> Open Food, tap the scanner, point it at the barcode, set the grams. That's your lunch logged against today's target. In some apps that scanner costs money. Here it's part of the free app.
>
> **[Scan a meal]**

**S3. The progress screen** (day 7)
- Subject: Your first week, side by side · A/B: Is your diet working? Look here
- Preview: Weight, calories and lifts on one screen.

> You've logged [N] workouts and [N] days of food. Open Progress: your weight, average calories and lifts sit on one screen. After a few weeks it shows whether the calories are doing what you want.
>
> **[Open Progress]**

**S4. Re-engage if quiet** (day 10, only if nothing was logged in 5 days)
- Subject: One question about ForgeForm · A/B: What got in the way?
- Preview: One line is enough.

> You haven't logged in a few days. What got in the way? A missing food, a confusing screen, or just life? Reply with one line. I read every answer and fix what I can.
>
> **[Reply]**

**S5. Pro, honestly** (day 21, active users only)
- Subject: What Pro adds, and what stays free · A/B: Keep your whole history
- Preview: Free stays free. Pro is for the long view.

> Everything you've used so far stays free. Pro is for the long view: your whole history beyond 90 days, personal bests per plan, vitamins and minerals, body measurements, and an adaptive calorie estimate from your own data. The annual plan starts with 2 free weeks, and you can cancel in the Play Store.
>
> **[See Pro]**

## 4. Technical setup

- **Tool:** an EU-hosted provider with automations, double opt-in and segments, for example Brevo. Its pricing was not checked this session, so confirm the free tier first.
- **Segmentation:** account type, language, client count or logs per week, plan tier, Pro status, signup date, last activity.
- **Compliance:**
  - These are service emails tied to the account; under GDPR they can rest on the contract.
  - Anything promotional, which the Pro email S5 arguably is, needs consent. Ask for it at registration as an unticked option, with double opt-in (§7 UWG).
  - Every email carries an unsubscribe link and the Impressum in the footer.
- **From name:** "[Your first name] from ForgeForm". A person gets replies.
- **Push as well:** the app already has local notifications and FCM. A solo user who turned email off can get S1 to S3 as in-app tips instead.

## 5. Targets (estimates; no benchmark checked this session)

| Metric | Trainers | Solo | Action if below |
|---|---|---|---|
| Open rate | 50% | 35% | Test subject lines and 7:00 local send time. Apple Mail Privacy inflates opens; trust clicks |
| Click rate | 15% | 8% | Shorten, move the button up |
| Unsubscribes per email | under 1% | under 2% | Cut S4 or merge T2 and T3 |
| Completion goal | 60% activated | 30% logging in week 2 | Calls for stalled trainers; fix the screen solo users name in S4 replies |
