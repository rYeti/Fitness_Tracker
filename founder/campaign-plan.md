<!-- /campaign-plan · 2026-10-29 · input: ForgeForm Trainer Console launch to German/DACH personal trainers, €0 budget, no existing audience, launch ASAP -->

# Campaign brief: Gründungs-Coach-Programm

Channels, CAC and metrics come from `founder/go-to-market.md`. This brief turns them into an 8-week campaign. Week 0 is the week the console is live at a real address and a Play Store link works for any client. Nothing public goes out before that.

## 1. Campaign overview

- **Name:** Gründungs-Coach-Programm (English: Founding Coach Programme)
- **Summary:** recruit the first German-speaking personal trainers to coach real clients in ForgeForm for free during the beta, in exchange for feedback and a price locked for life.
- **Primary objective:** 10 activated trainers (each with at least 1 client who logged on 3 or more days) by the end of week 6.
- **Secondary objectives:** 25 beta applications by week 6; 3 testimonials with permission by week 8; 5 trainers converted to the founding price by week 8.

## 2. Target audience

**Primary:** an independent personal trainer or online coach in Germany, Austria or Switzerland with 3 to 20 clients, who coaches nutrition as well as training. Today they piece the week together from WhatsApp, spreadsheets and the client's own apps. They find tools through other trainers and Instagram, and care most about saving their Sunday evening and looking professional to clients.

**Secondary:** trainers in their first year after a B-licence, who have no tool yet and nothing to switch from.

**Pain points:** chasing check-ins by hand; clients' food logs in another app; rewriting the same programme; being unsure whether WhatsApp is acceptable for health data.

**Where they spend time:** Instagram (their own sales channel), LinkedIn (studio owners), the gyms and studios where they rent space, FIBO in April.

**Buying stage:** mostly unaware that a German, nutrition-first tool exists. The campaign moves them from awareness to trial in one step, through a personal message.

## 3. Key messages

**Core message (DE):** "Deine Klienten loggen in ihrer App. Du siehst alles, und der Check-in füllt sich von selbst."
(EN: "Your clients log in their app. You see all of it, and the check-in fills itself in.")

| Supporting message | Proof point (shipped, in the repo) |
|---|---|
| "Sonntagabend-Check-ins in Minuten": sessions, average calories, days on target and the weight trend arrive already filled in | `docs/trainer-weekly-check-in.md` |
| "Ernährung ohne MyFitnessPal": clients log food in the same app, with barcode and a German food database; you set macros, including for rest days | BLS import, `docs/trainer-nutrition-targets.md` |
| "Gesundheitsdaten gehören nicht in WhatsApp": end-to-end encrypted chat, consent recorded, built for the DSGVO | `docs/chat-encryption.md`, `docs/legal-compliance-eu-de.md` |
| "Gründungspreis für immer": free in the beta, then 40% off any plan for as long as you stay | `founder/pricing-strategy.md` §6 |

**By channel:** Instagram is informal (du, short, one screenshot per point). LinkedIn speaks business (time saved, data protection, professionalism). A DM is personal: one line about their content, one line about the problem, one question.

**DM template (DE):**
> Hi [Name], dein Post zu [konkretes Thema] war stark. Kurze Frage: wie sammelst du die Ernährungsdaten deiner Klienten für den Check-in? Ich baue gerade ein Tool, das das automatisch macht, und suche 10 Coaches, die es im Alltag testen. Kostenlos, und der Preis bleibt danach dauerhaft 40% günstiger. Interesse?

## 4. Channel strategy

No paid channels: the budget is €0.

| Channel | Type | Why it fits | Format | Effort |
|---|---|---|---|---|
| Instagram DMs | Earned, direct | Where German online coaches sell and reply | Personal DM, then a call | High |
| Gym and studio visits | Earned, in person | Freelance trainers work in the same rooms | A 3-minute demo on the phone, a card | Medium |
| LinkedIn (founder profile) | Owned | Studio owners; credibility for later | Text posts, PDF carousels, link in the first comment | Medium |
| Instagram (ForgeForm account) | Owned | Proof for anyone who checks you out after a DM | Carousels and reels showing the real UI | Medium |
| Website (`website/`) | Owned | Application form, demo, comparison pages | A Gründungs-Coach section, Netlify Forms | Low |
| r/personaltraining | Earned, community | Feedback from coaches; English | Discussion posts, answers | Low |

## 5. Content calendar

| Week | Content piece | Channel | Owner/notes | Status |
|---|---|---|---|---|
| -2 | Deploy the console; release Android to production or open testing; finish the Impressum | Product | **Blocker for everything below** | To do |
| -2 | LinkedIn post 1: "Was nervt euch an Coaching-Software?" | LinkedIn | Question only, no link | To do |
| -2 | List 100 target coaches (handle, follower count, niche) | Spreadsheet | Source for weeks 0 to 6 | To do |
| -1 | Gründungs-Coach section + form on the website | Website | Needs the console live | To do |
| -1 | 90-second demo video (DE) | YouTube, linked from the site | Real UI; no placeholder data on screen | To do |
| -1 | Instagram carousel: the check-in in 5 minutes | Instagram | | To do |
| -1 | Discussion post on nutrition tracking | r/personaltraining | Read the rules first | To do |
| 0 | Launch carousel (6 slides) | LinkedIn, Tue to Thu 10:00 to 12:00 | Link in the first comment | To do |
| 0 | Reel: barcode → trainer sees it | Instagram | Story with the form link | To do |
| 0 to 6 | 10 DMs a day, every weekday | Instagram | Log replies in the spreadsheet | To do |
| 0 to 6 | 2 gym or studio visits a week | In person | | To do |
| 1 | Onboarding call with each new trainer (20 min) | Video call | Watch them send the first invite | To do |
| 1 | LinkedIn: the DSGVO/WhatsApp post | LinkedIn | | To do |
| 2 | Week-2 calls: what's missing, what's slow | Video call | Feeds the fix list | To do |
| 2 | Website page: "Trainerize Alternative auf Deutsch" | Website, LinkedIn carousel | Prices from `founder/competitor-matrix.md` | To do |
| 3 | Email 3 trainer educators about the referral offer | Email | | To do |
| 4 | Week-4 calls: ask for a quote | Video call | Permission in writing | To do |
| 4 | Website page: check-in template | Website, Instagram | | To do |
| 5 | Post the first real result (with permission) | LinkedIn, Instagram | Only a real quote | To do |
| 6 | Ask beta trainers to start paying at the founding price | Email + call | Beta ends; Stripe Checkout | To do |
| 7 | Add testimonials to the website | Website | Replace the placeholders | To do |
| 8 | Review against KPIs; decide on campaign 2 | Notes | | To do |

Leave about 20% of each week open for replies and trainers' problems: in a beta they come first.

## 6. Content pieces needed

| Asset | Contents | Priority | Ready by |
|---|---|---|---|
| Live console + Android production listing | The product, reachable | Must | Week -2 |
| Real Impressum and privacy policy | Operator name and address | Must | Week -2 |
| Website Gründungs-Coach section + form | Offer, 3 benefits, iPhone note, form | Must | Week -1 |
| DM template (DE) + 3 variations | See §3 | Must | Week -1 |
| 90-second demo video (DE) | Invite → log → console → check-in | Must | Week -1 |
| Launch carousel (6 slides, DE) | Problem, 3 screenshots, offer | Must | Week 0 |
| Onboarding checklist for trainers | Sign up, invite, assign a programme, set targets | Must | Week 0 |
| Instagram reel (barcode → console) | 30 seconds | Should | Week 0 |
| Comparison page "Trainerize Alternative" | Honest table, sources | Should | Week 2 |
| Check-in template page | 3 questions + screenshot | Nice | Week 4 |
| Business card with the form address | For gyms and FIBO | Nice | Week 1 |

## 7. Success metrics

| KPI | Target | Tracked with | Cadence |
|---|---|---|---|
| **Activated trainers (primary)** | 10 by week 6 | SQL on Active relationships joined to logs | Weekly |
| Beta applications | 25 by week 6 | Netlify Forms | Weekly |
| DM reply rate | 10% or more | Spreadsheet | Weekly |
| Clients logging 3+ days in week 1 | 60% | SQL by invite date | Weekly |
| Testimonials with permission | 3 by week 8 | Notes file | Week 4, week 8 |
| Founding-price conversions | 5 by week 8 | Stripe dashboard | Week 6 to 8 |

Review every Friday: 15 minutes, numbers first, then one thing to change next week.

## 8. Budget allocation

€0 cash. Time: 10 hours a week (see `founder/go-to-market.md` §6), 70% on direct outreach and calls, 20% on content, 10% on community. Contingency: the 20% of open calendar slots. The first cash spend, if any appears, is the FIBO trade ticket in April 2027.

## 9. Risks and mitigations

| Risk | Mitigation |
|---|---|
| A client can't install the app (iPhone, or Android stuck in the internal track) | Production or open-testing Android release before week 0; tell iPhone clients to use the web app; watch every first invite on the onboarding call |
| Too few DM replies with no social proof | Lead with a question about their work, not the product; test 3 first lines across 30 DMs each; move hours to gym visits if replies stay under 5% |
| Beta trainers churn before paying | Weekly calls; fix their top complaint first; the founding price only holds while subscribed |
| A legal complaint (missing Impressum, consent) | Finish the legal pages before week 0; no third-party scripts on the site |

## 10. Next steps

**This week**
1. Pick the console host and deploy `app.forgeform.com`.
2. Promote the Android build to production or open testing.
3. Write the Impressum with your real details.
4. Post LinkedIn post 1 and start the list of 100 coaches.

**Decisions only you can make:** the console host and domain; whether the beta is fully free or free for 6 weeks; the operator details for the Impressum; whether to build the reverse invite during the campaign or after it.
