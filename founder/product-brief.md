<!-- /product-brief · 2026-10-13 · input: (empty; idea from the repo and founder/validate-idea.md, founder/competitor-matrix.md, founder/pricing-strategy.md) -->

# ForgeForm product brief

Assumption: the idea in one sentence is "one German-language app for strength training and food, used alone or with a personal trainer, plus a console the trainer pays for."
Assumption: the focus follows the verdict in `founder/validate-idea.md`: trainers first, with non-trainers arriving through them and staying after coaching ends. Non-trainers stay in scope (`founder/facts.md`), as the secondary audience.

## 1. Problem statement

**Trainers.** An independent trainer coaching 15 clients collects their training through WhatsApp messages and screenshots, their food through photos or a separate app the trainer can't see into, and their progress in a spreadsheet updated by hand. Every Sunday the trainer rebuilds the week from those pieces: `[hours per week this takes; ask in the trainer demos from experiment 1]`. The tools that fix this are either English-only, or they charge extra for nutrition (Trainerize's add-on is $20 to $45 a month), or they have no nutrition at all (Hevy Coach), per `founder/competitor-matrix.md`.

**Non-trainers.** A gym-goer who tracks both training and protein runs two apps, typically Hevy and YAZIO, with two subscriptions and no view that puts a week of training next to a week of eating. Those who hire a trainer often move to the trainer's app and lose their history. Those who stop being coached lose access to it again.

**Who feels it most:** the trainer, because the cost is their own unpaid time every week. A non-trainer only feels it as friction.

## 2. Target audience

**Primary:** independent personal trainers in Germany and Austria with 8 to 25 clients, coaching partly online, who today chase workout notes and food photos across WhatsApp and Excel.

**Secondary:** German-speaking gym-goers aged 20 to 35 who log their lifts and track protein. They're reached mainly as those trainers' clients, and they keep using the app after coaching ends.

No personas are saved yet. Run `/persona-gen` for full profiles of both groups.

## 3. Value proposition

ForgeForm helps independent trainers in Germany and Austria coach 10 to 30 clients from one console, by giving every client a single German app for training and food that they keep after coaching ends. That's unlike Hevy Coach, which has no food logging, and unlike WhatsApp and Excel, which the trainer rebuilds by hand every week.

## 4. Core features (MVP)

Seven features. Everything else that's built waits until after launch.

1. **Offline workout log with sync.** Sets, reps, weight and RPE, saved on the phone and synced to the server.
   - Why it can't launch without it: it's the daily action. A log that loses a set loses the user, which is why sync reliability matters more than any feature on this list.
2. **Food and macro diary in German.** Meals by category, with a calorie and macro total per day.
   - Why: training and food in one app is the whole difference from Hevy.
3. **Invites, roster and paid licence.**
   - The trainer sends a code, the client redeems it and appears on the roster.
   - Solo, Pro and Studio are bought through Stripe, and each gives every client Pro.
   - Why: without it, there's no trainer, no revenue and no client loop.
4. **Workout builder with programme assignment.** The trainer builds a programme once and assigns copies to several clients.
   - Why: programming is the trainer's core job, and it's what they compare against TrueCoach.
5. **Trainer-set nutrition targets.** The trainer sets calorie and macro targets, separate for rest days if needed, and sees each client's daily intake against them.
   - Why: it's the feature Hevy Coach lacks and Trainerize sells as an add-on.
6. **Chat with attachments.** End-to-end encrypted text, photos, video and voice notes between trainer and client.
   - Why: it replaces WhatsApp. If trainers keep WhatsApp for messages, they keep it for everything.
7. **Auto-filled weekly check-in.** Sessions done, average calories, days on target and the weight trend arrive filled in, plus the client's three answers.
   - Why: it's the Sunday rebuild, done for the trainer. It's the one feature a demo can show saving time.

**Built, but not why anyone buys at launch:** body measurements, progress photos, exercise demo videos, micronutrients and nutrient pins. Don't polish them, demo them or document them for users until 10 trainers are paying.

## 5. Success metrics (first 90 days)

Definitions and queries are in `founder/metrics-dashboard.md`.

| KPI | Type | 90-day target |
|---|---|---|
| Trainer activation: new trainers with an Active client within 14 days | Leading | 50% |
| Client logging: Active clients who logged a workout or meal in the last 7 days | Leading | 70% |
| Week-1 retention: new users who log again on days 7 to 13 | Leading | 35% |
| Seat-limit conversion: Free trainers at 3 clients who pay within 30 days | Leading | 25% |
| Paying trainers | Revenue | 10 (€700 MRR at €70 ARPU) |

## 6. Risks and assumptions

All three are the experiments in `founder/validate-idea.md`.

**1. Trainers using WhatsApp and Excel will pay €39 a month.**
- How to test: message 30 trainers in one city, offering a demo and the founding price.
- Pass: 6 demos and 2 card-required trials.
- Time and cost: 10 days, €0.

**2. Coached clients log both training and food in one app.**
- How to test: 2 trainers with 3 clients each on Free, for 14 days.
- Pass: 4 of 6 clients log on at least 10 days, and 3 log food on at least 7.
- Time and cost: 14 days, €60.

**3. "One app instead of Hevy plus YAZIO" pulls non-trainers on its own.**
- How to test: a German landing page with €120 of Instagram ads.
- Pass: 300 clicks, and at least 8% of visitors leave an email.
- Time and cost: 7 days, €120.

**If 1 fails, stop.** The verdict depends on it. If 2 fails, the nutrition half is a feature nobody uses. If 3 fails, non-trainers stay a by-product of the trainer loop and get no acquisition budget.

## 7. Go-to-market snapshot

**1. Direct messages and gym visits to trainers in one city.**
- CAC estimate: €100 to €200 per paying trainer. Arithmetic: 30 messages, 6 demos and 1 to 2 paying trainers, at about 6 hours of your time valued at €30 an hour.
- Why it's first: it's the only channel that also teaches you why trainers say no.

**2. German trainer communities.** That means Facebook groups and forums for "Personal Trainer" and online coaches, plus the course providers that certify trainers. Confirm which groups are active before posting.
- CAC estimate: €30 to €80 a trainer, mostly your time posting demos and answering questions.

**3. The client loop.**
- Every paying trainer brings 10 or more clients into the app at a CAC of €0.
- A client whose coaching ends keeps their history and gets the consumer Pro offer.
- Paid consumer ads only start if risk 3 passes. CAC for those: Not known until experiment 3 measures the cost per click.

**Growth tactic: make the Pro gift the trainer's sales pitch.** Give every paying trainer a one-page German PDF for prospective clients: "Coaching with me includes ForgeForm Pro, worth €4.89 a month." The trainer uses your product as a perk in their own sales, and each new client of theirs is a new ForgeForm user. When coaching ends, the app already warns the client and offers their own Pro (`_TraineeProNotice`). Make that offer the €29.99 founding annual price from `founder/pricing-strategy.md`, so a lapsing client converts instead of leaving.
