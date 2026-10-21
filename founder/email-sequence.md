<!-- /email-sequence · 2026-10-21 · input: run every founder skill for ForgeForm; context from founder/ and the repo docs -->

# Trainer onboarding email sequence

Assumption: the goal is onboarding (activation) for new trainer signups. Copy is in English here; send it in German to German-language accounts. Translate it properly; don't machine-cut it.
Assumption: the sender is the founder, signing as `[Your first name]`.
Blocker: transactional email goes through a personal Gmail account today (`docs/legal-compliance-eu-de.md`). Move to a provider on your own domain before sending any of this.

## 1. Sequence strategy

- **Goal:** activate. The definition: 3 Active clients and 1 assigned programme within 14 days, matching the campaign KPI.
- **Trigger:** trainer registration ("Coaching clients" account type).
- **Length:** 6 emails over 14 days. Each email skips itself once its step is done.
- **Success metric:** 60% of signups activated by day 14.

The emails follow the critical flow in `founder/mvp-scope.md`: invite, then programme, then targets, then the first check-in, then upgrade.

## 2. The emails

### Email 1: Welcome and first invite
- **Timing:** immediately.
- **Subject:** Your console is ready. Invite one client
- **A/B:** Start with one client today
- **Preview:** It takes about 3 minutes on their side.

> Hi [First name],
>
> I'm [Your first name], I built ForgeForm. Thanks for signing up.
>
> One thing to do today: invite one client you see this week. Open Clients, tap Invite, and send them the code. They install ForgeForm on Android, enter it, and you'll see them on your dashboard.
>
> Pick someone who already sends you their training. They'll notice the difference first.
>
> **[Invite a client]** → console Clients page
>
> [Your first name]
>
> P.S. Reply to this email if anything is unclear. It comes straight to me.

### Email 2: Quick win, assign a programme
- **Timing:** day 1, if a client has joined.
- **Subject:** Give your client a plan in 60 seconds
- **A/B:** Build once, assign to every client
- **Preview:** Your library saves you the copy and paste.

> Hi [First name],
>
> Your first client is in. Now give them something to do.
>
> In Library, build the programme you write most often, your 4-day split for example. Then assign it. Your client gets their own copy, so you can change theirs without touching the library, and the library without touching theirs.
>
> Next client, it's one tap.
>
> **[Open Library]** → console Library
>
> [Your first name]

### Email 3: Core feature, nutrition targets
- **Timing:** day 3.
- **Subject:** Set their calories, including rest days
- **A/B:** Nutrition without a second app
- **Preview:** Targets show up in your client's Food tab.

> Hi [First name],
>
> Most of my trainers coach food as well as training. In ForgeForm you set calorie and macro targets for each client, with separate targets for rest days if you want them, and they appear in the client's own Food tab.
>
> When they log meals, you see the diary and how many days they hit protein. No screenshots.
>
> **[Set targets]** → Client detail, Nutrition
>
> [Your first name]

### Email 4: Proof, the check-in
- **Timing:** day 5.
- **Subject:** Your first check-in fills itself in
- **A/B:** What Sunday night could look like
- **Preview:** Sessions, calories, weight. Already done.

> Hi [First name],
>
> At the end of the week, ask your client for a check-in. When they submit it, the numbers are already there: sessions done, average calories, days on target, weight trend. You read their three answers and reply.
>
> [Quote from a founding trainer about how long check-ins took before and after]
>
> **[Request a check-in]** → Check-ins
>
> [Your first name]

### Email 5: Help, or upgrade
- **Timing:** day 7.
- **Two versions:**
  - *If fewer than 3 clients:* a help offer.
  - *If 3 clients:* the upgrade.
- **Subject (help):** Stuck anywhere? 15 minutes with me
- **Subject (upgrade):** Your 4th client needs Solo
- **Preview:** I'll set it up with you.

> Hi [First name],
>
> You've got [N] clients in ForgeForm. If something got in the way of inviting the rest, I'd like to hear it. Book 15 minutes and we'll do it together.
>
> (Upgrade version: You're at your 3 free clients. Solo covers 10, includes ForgeForm Pro for every client, and starts with a 14-day trial. The price including VAT is on the plan page.)
>
> **[Book 15 minutes]** / **[See plans]**
>
> [Your first name]

### Email 6: Recap and feedback
- **Timing:** day 14.
- **Subject:** One question about your first two weeks
- **A/B:** What should I fix first?
- **Preview:** One line is enough.

> Hi [First name],
>
> Two weeks in. Your clients logged [N] sessions and [N] days of meals, and you reviewed [N] check-ins.
>
> One question: what's the one thing that would make you move every client onto ForgeForm? Just reply. I read every answer.
>
> **[Reply]**
>
> [Your first name]

## 3. Technical setup

- **Tool:** an EU-hosted email provider with automations and double opt-in. Brevo is one example. Its pricing was not checked this session, so confirm the free tier on its pricing page before choosing.
- **Segmentation:** account language, client count, programmes assigned, targets set, check-ins requested, plan tier, signup date.
- **Unsubscribes:**
  - These are onboarding emails tied to the service. Under GDPR they can rest on the contract.
  - Anything promotional needs consent and double opt-in (§7 UWG in Germany).
  - Every email carries an unsubscribe link and the Impressum details in the footer.
- **From name:** "[Your first name] from ForgeForm". A person gets replies, and replies are the feedback you need now.

## 4. Targets (estimates; no published benchmark was checked this session)

| Metric | Target | Source | Action if below |
|---|---|---|---|
| Open rate | 50% | Estimate (small, opted-in B2B list); Apple Mail Privacy Protection inflates it | Test subject lines, send at 7:00 local time |
| Click rate | 15% | Estimate | Shorten the email, move the button up |
| Unsubscribe rate | under 1% per email | Estimate | Drop email 6 or merge emails 2 and 3 |
| Sequence completion (activated by day 14) | 60% | Campaign KPI | Book calls with everyone who stalls at the invite step |
