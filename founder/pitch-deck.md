<!-- /pitch-deck · 2026-10-21 · input: run every founder skill for ForgeForm; context from founder/ and the repo docs -->

# Pitch deck outline: ForgeForm

Assumption: this deck is sent ahead (read without you), so slides carry fuller text and there are no speaker notes.
Assumption: no raise amount is set. `founder/fundraise-prep.md` says to wait for campaign results, so this deck is a draft for March 2027 and the numbers stay as placeholders.

## Slide 1: Title
**Headline:** ForgeForm: personal trainers see what their clients actually trained and ate, in one console
- ForgeForm. [Your name], founder.
- Party test: "An app for coaches. Their clients log workouts and meals, and the coach sees it all."
- **Visual:** the app icon and the pre-filled check-in card.

## Slide 2: Problem
**Headline:** Independent PTs lose about [N] hours a week reassembling each client's week from WhatsApp, spreadsheets and screenshots
- Persona estimate: 6 hours a week for 18 clients (to be replaced with interview data).
- [Number of self-employed PTs in DACH, sourced].
- Today: WhatsApp, Google Sheets and MyFitnessPal screenshots. Clients forget, and coaches coach blind.
- **Visual:** a chaotic phone screen versus a weekly calendar.

## Slide 3: Solution
**Headline:** Clients log in their app; the trainer reads it in one console
- Check-ins arrive pre-filled: sessions, average calories, days on target, weight trend.
- Build a programme once, assign copies to every client.
- Calorie and macro targets, rest days included, show in the client's app.
- **Visual:** console dashboard screenshot (`website/assets/shots`).

## Slide 4: Product
**Headline:** From invite to the first pre-filled check-in in one week, with 15 minutes of the trainer's time
1. Invite with a code.
2. Assign a programme and set targets.
3. The client logs sets and meals.
4. The check-in fills itself in.

- The unexpected moment: the trainer opens the check-in and the numbers are already there.
- **Visual:** before (WhatsApp and a sheet) and after (check-in card) side by side.

## Slide 5: Market
**Headline:** [N] independent PTs in DACH; [N]% already pay for coaching software
- Bottom-up SAM: [N PTs] × 25% paying × 90 EUR × 12 = [X] EUR.
- SOM in 3 years: 1,000 trainers × 90 × 12 = about 1.08M EUR ARR (estimate).
- Why now:
  - English-led tools don't advertise German interfaces or GDPR handling;
  - German health-data law raises the bar for coaches using WhatsApp.
- **Visual:** a bottom-up funnel.

## Slide 6: Traction
**Headline:** [N] activated trainers coaching [N] clients after the 12-week launch
- [Activated trainers], [invite redemption %], [weekly logging clients %], [paid trainers], [trial-to-paid %].
- Today (Oct 2026): 0 users. The product is shipped on Android and the web, through 36 builds of version 1.0.2.
- **Visual:** a weekly activated-trainers line chart from the campaign.

## Slide 7: Business model
**Headline:** Coaches pay per client band; every paid plan includes Pro for their clients
- Free 3 clients · Solo 49 for 10 · Pro 119 for 30 · Studio 239 for 100 (recommended prices, `founder/pricing-strategy.md`).
- Gross margin about 97% (estimate). CAC [N]. LTV [N]. LTV/CAC [N].
- 24-month projection: [N] trainers × [ARPU] with [churn %] stated.
- **Visual:** the plan table.

## Slide 8: Competition
**Headline:** Rivals are English-first and charge extra for nutrition; ForgeForm is German-first with nutrition included
- 2×2, axes: "German and GDPR-first" × "Training and nutrition included".
- Trainerize, Everfit (nutrition as add-ons), Hevy Coach (no nutrition), TrueCoach, My PT Hub.
- Defensible because:
  - check-ins are computed from logs;
  - compliance work is built in (consent recorded and enforced, no trackers, Frankfurt servers).
- **Visual:** the 2×2 with sources in a footnote.

## Slide 9: Go-to-market
**Headline:** Trainers come one by one through peers; each trainer brings 3 to 30 clients at no cost
- Main channel: personal outreach and founding trainers. CAC [N].
- Partners: certification schools.
- What the money changes: a commercial hire, iOS, and paid acquisition once activation is proven.
- **Visual:** the trainer to client loop diagram.

## Slide 10: Team
**Headline:** [Your name] built the whole product alone: apps, console, API, sync and compliance
- 36 builds shipped, end-to-end encrypted chat, offline sync and GDPR-driven design.
- [Coaching or fitness background, if any].
- Hire this round pays for: a commercial lead from the DACH fitness industry.
- **Visual:** photo and a short timeline.

## Slide 11: The ask
**Headline:** Raising [amount] for 18 months to reach [N] paying trainers
- Use of funds:
  - 40% team (commercial hire);
  - 25% product (iOS, client billing);
  - 25% acquisition;
  - 10% legal and operations.
- Milestones: [N] paying trainers, [X] EUR MRR, launch in a second market.
- Next round: [when], at [metric].
- **Visual:** a milestone bar.

## Slide 12: Closing
**Headline:** Every personal trainer in Europe should know what their clients actually did last week
- [Email], [website].
- The data point to remember: [hours saved per trainer per week, from interviews].

## Appendix
1. Technical architecture: Flutter, ASP.NET Core in Frankfurt, offline-first sync, E2E chat.
2. Compliance: GDPR health-data consent, minimum age 16 enforced by the API, no third-party requests.
3. Founding-trainer case studies.
4. Detailed competitor matrix (`founder/competitor-matrix.md`).
5. Pricing and unit economics.

## Numbers to find
- self-employed PTs in DACH (sourced);
- share of PTs paying for software;
- hours saved per trainer per week (interviews);
- activated trainers, redemption %, logging %, paid trainers, trial-to-paid % (campaign);
- CAC, LTV, churn;
- raise amount and next-round timing;
- founder background.

## Checklist
- [x] Every headline states a takeaway.
- [x] One idea per slide.
- [ ] Body text under 30 words: not needed, this is a sent-ahead deck.
- [x] Order: problem, solution, proof, opportunity, team, ask.
