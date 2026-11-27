<!-- /pitch-deck · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Pitch deck outline: ForgeForm

Assumption: the deck is sent ahead, so slides carry fuller text and there are no speaker notes.
Assumption: no raise is set. This is a draft for about March 2027 (`founder/fundraise-prep.md`), so the numbers are placeholders.

## Slide 1: Title
**Headline:** ForgeForm: one app for training and nutrition, with your coach in the same app
- ForgeForm. [Your name], founder.
- Party test: "A fitness app for lifting and food together. Personal trainers coach their clients through it."
- **Visual:** app progress screen beside the console check-in card.

## Slide 2: Problem
**Headline:** Lifters split training and food across two apps, and their coaches rebuild the week by hand
- Solo users:
  - a training app (Hevy $23.99 a year) plus a calorie app (YAZIO about 30 to 50 EUR, MyFitnessPal $79.99);
  - neither app sees the other.
- Trainers:
  - [N] hours a week reassembling clients' weeks from WhatsApp and screenshots;
  - persona estimate 6 hours for 18 clients, to be replaced with interview data.
- **Visual:** two phones with two apps, and a WhatsApp thread full of screenshots.

## Slide 3: Solution
**Headline:** ForgeForm puts training and nutrition in one app, and lets a coach see it in one console
- Free:
  - workouts with 873 exercises;
  - barcode scanning;
  - targets;
  - 90 days of progress.
- Pro (49.99 EUR a year): all-time history, personal bests, micronutrients, measurements, an adaptive calorie estimate.
- Console:
  - programme library;
  - nutrition targets;
  - check-ins that fill themselves in from logs.
- **Visual:** app screens and a console screenshot (`website/assets/shots`).

## Slide 4: Product
**Headline:** A solo user becomes a coached client with one invite code, and keeps their history
1. A solo user logs workouts and meals for weeks.
2. They hire a PT, who sends an invite link.
3. The PT's first check-in already shows the past weeks.
4. The PT's licence gives the client Pro.

- Verified end to end in two browser checks (22 Oct, 27 Nov): invite link, consent, history carried over, sets visible to the coach, encrypted chat, targets, pre-filled check-in with the trainer's own questions (`founder/feature-check.md`).
- **Visual:** the loop diagram, with screenshots from `founder/feature-check/` (06, 09, 10).

## Slide 5: Market
**Headline:** [N] million DACH adults use fitness apps; [N] personal trainers coach them
- Solo, bottom-up:

| Step | Value |
|---|---|
| German adults using fitness apps regularly | [N] (Statista put it at 23% of 18 to 64 year olds; date and source to confirm) |
| Using one that tracks both training and food | [N]% |
| Price | 49.99 EUR |
| Market | [X] |

- Trainers: [N PTs, sourced] × 25% paying × 90 EUR × 12 = [X]. Statista says no reliable PT total exists, so a source is still needed.
- Why now:
  - rivals split the category in two;
  - German health-data law raises the bar;
  - coaching has moved online.
- **Visual:** two bottom-up funnels.

## Slide 6: Traction
**Headline:** [N] activated trainers, [N] solo users, [N] paying after 12 weeks
- [Activated trainers], [invite redemption %], [solo week-2 logging %], [store rating and count], [paying trainers], [Pro subscribers].
- Today (Nov 2026): 0 users recorded; Android shipped to the internal track; console and website live on `forgeform.de`; version 1.0.2 at build 45.
- **Visual:** weekly activated trainers, and solo week-2 retention by cohort.

## Slide 7: Business model
**Headline:** Two revenue lines from one codebase: Pro subscriptions and trainer licences
- **Pro:** 6.99 EUR a month or 49.99 EUR a year (recommended), about 2.98 EUR net a month after VAT and store fee (estimate).
- **Trainer licences:**
  - Solo 49 for 10 clients;
  - Pro 119 for 30;
  - Studio 239 for 100;
  - Pro included for every client.
- Gross margin about 97% (estimate). CAC [N]. LTV [N].
- 24-month projection: [N] trainers × [ARPU] + [N] subscribers × 35.71 net a year.
- **Visual:** the two price tables.

## Slide 8: Competition
**Headline:** Rivals cover either training or nutrition, and either solo users or coaches; ForgeForm covers both twice
- 2×2 axes: "training and nutrition in one app" × "solo and coached in the same app".
- Hevy/Hevy Coach: training only. YAZIO, FDDB, MyFitnessPal: nutrition only. MacroFactor: both, as two apps at $89.99, no coaching. Trainerize and Everfit: coaching, with nutrition as a paid add-on.
- Defensible because of German and GDPR-first design (an encrypted database on the phone, health-data consent enforced by the API), pre-filled check-ins and the bridge from solo to coached.
- **Visual:** the 2×2 with a sources footnote.

## Slide 9: Go-to-market
**Headline:** Trainers bring users for free; users bring ratings; ratings bring store users
- Trainers: personal outreach and certification schools. CAC [N].
- Each trainer installs the app for 3 to 30 clients.
- Store: German ASO first. Paid installs only after 20+ ratings.
- iPhone: the web app from the Home Screen until an App Store app exists. Show it only once W1 is fixed.
- What the money changes: iOS, a growth hire, paid acquisition.
- **Visual:** the flywheel.

## Slide 10: Team
**Headline:** [Your name] built both apps, the console and the API alone
- Offline sync, end-to-end encrypted chat, two billing systems and GDPR-driven design.
- [Fitness or coaching background].
- Hire: a growth lead from DACH fitness.
- **Visual:** photo and a short timeline.

## Slide 11: The ask
**Headline:** Raising [amount] for 18 months to reach [N] trainers and [N] subscribers
- Use of funds:

| Bucket | Share |
|---|---|
| Team | 40% |
| Product (iOS, Health Connect, client billing) | 25% |
| Acquisition | 25% |
| Legal and operations | 10% |

- Milestones: [MRR], [trainers], [subscribers], a second market.
- **Visual:** a milestone bar.

## Slide 12: Closing
**Headline:** Everyone who trains should see whether it's working, alone or with a coach
- [Email] · [website].
- Remember: [hours saved per trainer per week, from interviews].

## Appendix
1. Architecture: Flutter on phone, web and desktop; ASP.NET Core in Frankfurt; offline-first sync; E2E chat.
2. Compliance: health-data consent enforced by the API, minimum age 16, no third-party requests.
3. Founding-trainer case studies and store reviews.
4. Competitor matrix (`founder/competitor-matrix.md`).
5. Pricing and unit economics per side.

## Numbers to find
- DACH fitness-app users (dated source);
- DACH personal trainers (sourced);
- share of PTs paying for software;
- hours saved per trainer;
- campaign results;
- store rating and count;
- solo retention by cohort;
- CAC and LTV per side;
- raise amount;
- founder background.

## Checklist
- [x] Every headline states a takeaway.
- [x] One idea per slide.
- [x] Story order: problem, solution, proof, opportunity, team, ask.
- [ ] Under 30 words per slide: not required for a sent-ahead deck.
