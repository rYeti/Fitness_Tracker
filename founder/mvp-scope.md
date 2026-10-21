<!-- /mvp-scope · 2026-10-21 · input: run every founder skill for ForgeForm; context from founder/ and the repo docs -->

# MVP scope: ForgeForm Trainer Console

The usual MVP question is "what to build". ForgeForm has already built well past an MVP: about 20 shipped features across two apps and an API. So this scope answers a different question: **what has to work for the first 10 trainers, what to stop building, and what to freeze.**

## 1. Feature triage (shipped and wished-for)

| Feature | Category | Reasoning |
|---|---|---|
| Trainer registration, invite code, roster | Must have | No relationship, no product |
| Programme library and assign | Must have | A trainer's first deliverable to a new client |
| Session review | Must have | The proof of training that WhatsApp can't give |
| Nutrition targets and diary view | Must have | Half of most PTs' coaching |
| Pre-filled weekly check-in and inbox | Must have | The differentiator; the reason to switch |
| Chat (E2E encrypted, attachments) | Should have | Trainers can keep WhatsApp at first, but switching it is what makes them stay |
| Progress photos, body measurements | Should have | Check-in material, not day-one work |
| Trainer demo videos | Should have | Nice for online coaches |
| Micronutrient pins | Won't have (freeze) | Shipped; stop extending until 30 paying trainers ask |
| Plan schedules (Cycle, Extend) | Should have | Shipped; keep as is |
| iOS app | Must have (gap) | The invite loop fails for every iPhone client |
| Hosted console URL | Must have (gap) | Trainers have nowhere to go |
| Client billing (Stripe Connect) | Won't have | Big, legally heavy; trainers already bill some other way |
| Wearables import | Won't have | No trainer has asked yet |
| White-label or branded app | Won't have | A studio feature; studios aren't the target |
| Studio multi-trainer accounts | Won't have | Persona 3, tertiary |
| Automation and habits | Won't have | Everfit sells it; no evidence it's needed first |
| Server-side data export | Should have | A GDPR obligation (`docs/legal-compliance-eu-de.md`), not a sales feature |

## 2. MVP definition

**A trainer can invite a client, assign a programme and set nutrition targets, then read that client's first pre-filled weekly check-in, in under 15 minutes of their own time.**

The features that make that possible:
1. Registration and invite.
2. Programme library and assign.
3. Nutrition targets.
4. Pre-filled check-in.
5. A hosted console.
6. An app the client can install, on both phone platforms.

## 3. User flow

```
Step 1: Trainer opens the hosted console and registers as "Coaching clients" (60 s)
Step 2: Trainer sends an invite code; the client installs the app and joins (client side, 3 to 5 min)
Step 3: Trainer assigns a library programme and sets calorie and macro targets (60 s each)
Step 4: A week later, the check-in arrives already filled; trainer reads it and replies (value)
Step 5: Trainer invites client 4, hits the free limit, starts the paid trial (conversion)
```

## 4. Technical scope

- **Build vs. buy (current):**
  - auth is built (JWT and refresh tokens);
  - payments are bought (Stripe for trainers, RevenueCat for consumer Pro);
  - push uses FCM;
  - files go to S3-compatible storage (R2).
  - Email must move from a personal Gmail to a provider on your own domain. Buy it; don't build it.
- **Stack:** Flutter (app, console, web), ASP.NET Core on Cloud Run in `europe-west3`, Postgres. Keep it. Changing anything now is a cost with no customer behind it.
- **Remaining build time for one developer (estimate):**

| Item | Estimate |
|---|---|
| Console hosting plus the deploy step in `web.yml` | 1 day |
| iOS build, signing, TestFlight, App Store review | 1 to 2 weeks (needs a Mac and an Apple Developer account) |
| Email provider switch | 1 day |
| Studio seats in code matching the price list (100 vs 200) | 1 hour |
| Legal pages (`/impressum`, `/terms`) | Text, not code: the operator decision first |
| **Total** | **About 3 weeks** |

- **Hosting:** the console is a static bundle. Any static host works if it rewrites unknown paths to `/index.html` (`CLAUDE.md`). The website already deploys to Netlify, so the console can go there too. Current free-tier limits were not checked this session.

## 5. What you're not building, and why

| Feature | Why it feels important | Why it doesn't matter yet | Revisit when |
|---|---|---|---|
| Client billing | Rivals have it | Trainers bill by transfer or PayPal today; switching that is a second migration | 20 paying trainers ask |
| Wearables | Coaches mention steps and sleep | No trainer has asked; adds consent and data scope | 5 of the first 30 ask unprompted |
| Branded app | Looks professional | Costs a store listing per trainer | A studio offers to pay for it |
| Studio accounts | Bigger contracts | One sales cycle per studio; no trainer base yet | 50 activated trainers |
| AI features (plan or macro suggestions) | Trendy | Liability for health advice; no evidence trainers want it | Trainers ask unprompted |

## 6. Launch criteria

**Must work:**
- [ ] Console reachable at a public URL with the Impressum linked.
- [ ] Register as a trainer, create an invite, client joins on Android and on iPhone.
- [ ] Assign a programme; the client sees it on the phone.
- [ ] Set targets; the client sees them in the Food tab.
- [ ] Client logs a week; the check-in arrives filled.
- [ ] Chat works both ways.
- [ ] Stripe trial starts with a card, and the price shown includes VAT and the billing period.

**Can be rough:**
- the tablet layout (600 to 1024 px);
- the English website;
- the console's dark mode not following the phone's theme setting.

**Test with the first 10 trainers:** do they read the second check-in? A trainer who opens week two's check-in has changed their Sunday.
