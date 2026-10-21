<!-- /product-brief · 2026-10-21 · input: run every founder skill for ForgeForm; context from founder/ and the repo docs -->

# Product brief: ForgeForm Trainer Console

Assumption: the one-sentence idea is "a browser workspace where German-speaking personal trainers coach every client's training and nutrition from what the client logs in the ForgeForm app".

## 1. Problem statement

Independent PTs run each client's week across three or four tools:
- WhatsApp for chat;
- a spreadsheet or PDF for plans;
- a separate nutrition app the client may or may not use;
- photos in the camera roll.

Before every weekly check-in the trainer reassembles the week by hand. The persona estimate is about 6 hours a week for 18 clients (`founder/persona-gen.md`). Hybrid PTs with 10 to 30 clients feel it most, because they coach between sessions and do the admin at night.

## 2. Target audience

Independent personal trainers in Germany with 5 to 30 clients, coaching in person and online, who do their admin on WhatsApp and spreadsheets and lose their Sunday evening to check-ins (persona: Jana Keller).

## 3. Value proposition

ForgeForm helps independent PTs see every client's training and nutrition in one console by reading it straight from the client's own app. Unlike WhatsApp and spreadsheets, which depend on clients reporting back, and English-only coaching tools, which clients stop using, it shows the trainer what was actually logged.

## 4. Core features (already shipped)

1. **Invite and roster.** A trainer invites a client with a code; the roster shows adherence and KPIs. Without it there is no relationship to coach.
2. **Programme library and workout builder.** Build once, assign independent copies. Plans are the first thing a trainer delivers.
3. **Session review.** Every logged set with weight, reps, RPE and notes. This is the proof the client trained, and the reason not to use WhatsApp.
4. **Nutrition targets and diary view.** Calorie and macro targets, separate rest-day targets, meal templates. Half the job for most PTs is nutrition, and rivals charge it as an add-on.
5. **Pre-filled weekly check-in and inbox.** Sessions, average calories, days on target and weight trend are filled from logs, plus three answers. This is the differentiator; without it ForgeForm is a weaker Trainerize.
6. **End-to-end encrypted chat with attachments.** It replaces WhatsApp. A coach won't move tools if chat stays elsewhere.
7. **German interface and GDPR basics.** Health-data consent is recorded, servers are in Frankfurt, and the web bundle loads no trackers. This is the wedge against English-led rivals.

Shipped but not in the core: progress photos, body measurements, the trainer's own demo videos, micronutrients.

## 5. Success metrics (90 days, aligned with the "Coach ohne Chaos" campaign)

| KPI | Type | Target |
|---|---|---|
| Activated trainers (3+ Active clients and 1+ assigned programme within 14 days) | Leading | 50 by 17 Jan 2027 |
| Invite redemption rate | Leading | 60% or more |
| Clients with 2+ weeks of logs | Leading | 150 |
| Check-ins reviewed per week | Engagement | 100 by week 12 |
| Paid trainer licences | Revenue | 12 |

## 6. Risks and assumptions

1. **PTs will move their roster for pre-filled check-ins.**
   - Test: 50 personal DMs with a check-in screenshot.
   - Pass: 10 yes replies and 5 onboarding calls in 2 weeks.
   - Cost: 0 EUR.
2. **Clients will log daily without being chased.**
   - Test: 5 trainers × 3 clients for 14 days.
   - Pass: 70% log on 5 or more days a week.
   - Cost: 0 EUR.
3. **Android-only does not kill the invite loop.**
   - Test: ask every trainer on the call how many of their clients use an iPhone.
   - Pass: under 40% iPhone.
   - Cost: 0 EUR.

## 7. Go-to-market snapshot

| Channel | Estimated CAC (estimate) | Note |
|---|---|---|
| Instagram DMs and onboarding calls | 0 EUR, about 1 hour per activated trainer | Core of weeks 1 to 6 |
| Certification schools (guest lesson on GDPR in coaching) | 0 to sponsorship fee | Reaches new PTs as they start out |
| Meta ads, from week 6 | 40 to 150 EUR per activated trainer | Only after the activation rate is known |

**Product-specific tactic:** the client's first screen after redeeming an invite names the trainer ("Jana coaches you in ForgeForm"). Clients have gym friends who coach, and that screen reaches them at no cost.

Full detail: `founder/go-to-market.md` and the campaign brief.
