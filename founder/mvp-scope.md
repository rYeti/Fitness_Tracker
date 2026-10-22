<!-- /mvp-scope · 2026-10-22 · input: rerun after a Playwright feature check of both clients (founder/feature-check.md) -->

# MVP scope: ForgeForm

ForgeForm is past an MVP:
- 342 Dart files and 147 test files in the app;
- a full API;
- 36 builds of version 1.0.2.

So this scope answers three questions: what must work for the first trainers and the first store users, what to stop building, and what to freeze.

## 1. Feature triage

| Feature | Side | Category | Reasoning |
|---|---|---|---|
| Account, sync, offline logging, EN/DE | Both | Must have | The base of everything |
| Workout logging, 873 exercises, plans | Both | Must have | Half the product |
| Food diary, barcode scan, targets | Both | Must have | The other half |
| 90-day progress charts (free) | Solo | Must have | Without visible progress a solo user leaves in week 2 |
| Pro paywall with 2-week trial | Solo | Must have | The solo app's only revenue |
| Invite, roster, programme library | Console | Must have | No coaching without them |
| Session review, nutrition targets | Console | Must have | The proof WhatsApp can't give |
| Pre-filled check-in and inbox | Console | Must have | The differentiator |
| E2E chat with attachments | Console | Should have | Trainers can keep WhatsApp at first |
| Progress photos, measurements, demo videos | Both | Should have | Shipped; keep |
| Micronutrients, correlation chart, adaptive estimate | Solo Pro | Should have | Shipped Pro reasons; freeze |
| **iOS app** | Both | **Must have (gap)** | Blocks both audiences |
| **Public Play Store listing with screenshots in DE and EN** | Solo | **Must have (gap)** | Solo users can't find an internal-track app |
| **Hosted console URL** | Console | **Must have (gap)** | Trainers have nowhere to go |
| Health Connect / Apple Health | Solo | Won't have yet | Expected, but not needed to log a workout and a meal |
| Client billing | Console | Won't have | Big and legally heavy |
| Lifetime purchase | Solo | Won't have | Revisit after 100 subscribers |
| Branded app, studio accounts, automation, AI | Console | Won't have | No evidence anyone needs them first |
| "Find a coach" directory | Both | Won't have | Needs trainers first |

## 2. MVP definition

- **Solo:** a gym-goer can install ForgeForm, log today's workout and scan today's lunch in under 5 minutes, and see both on one progress screen by the end of the week.
- **Console:** a trainer can invite a client, assign a programme and set targets in under 15 minutes, and read that client's first pre-filled check-in a week later.

Gaps that stand between that and today. The browser check (`founder/feature-check.md`) added the first two:
1. **D1:** a rest day saved with a 0-minute duration blocks the plan's sync;
2. **D2:** invented weight defaults on a new account;
3. a public store listing;
4. iOS;
5. a hosted console;
6. a working email sender;
7. the Impressum and terms pages.

## 3. User flows

**Solo**
```
Step 1: Finds ForgeForm in Play Store search, installs (60 s)
Step 2: Registers, consents to health data, 3-page profile gives a calorie target (60 s)
Step 3: Logs a workout from a built-in plan, scans a barcode for lunch (2 to 3 min)
Step 4: After 1 to 2 weeks the progress screen shows weight, calories and lifts together (value)
Step 5: Hits the 90-day history limit or wants personal bests: starts the 2-week trial (conversion)
```

**Console**
```
Step 1: Trainer registers as "Coaching clients" in the browser (60 s)
Step 2: Sends an invite code; the client installs and joins (3 to 5 min, client side)
Step 3: Assigns a programme and sets targets (60 s each)
Step 4: A week later the check-in arrives filled in (value)
Step 5: Invites client 4: starts the paid trial (conversion)
```

## 4. Technical scope

- **Build vs. buy, kept:**
  - auth is built;
  - Stripe (trainers) and RevenueCat (solo Pro) are bought;
  - FCM for push;
  - R2 for files;
  - Open Food Facts for barcodes.
- **Buy, not yet done:** an email provider on your own domain, replacing the personal Gmail.
- **Stack:** Flutter, ASP.NET Core on Cloud Run in Frankfurt, Postgres. No changes.

**Remaining work for one developer (estimates):**

| Item | Time |
|---|---|
| Fix D1: give the rest-day workout a valid duration and heal stuck rows with a migration (`docs/mobile-data-usage.md`) | 1 day |
| Fix D2: no invented weights; show an empty state until the first weigh-in | 0.5 day |
| Fix D3 (Free-choice switch ungated in the plan editor) and D4 (plan start date one day early in the console) | 0.5 day |
| Console hosting plus the deploy step in `web.yml` | 1 day |
| Play production listing: store text and 8 screenshots in DE and EN, data-safety form, content rating | 2 to 3 days |
| iOS: signing, privacy strings (already added), App Store listing, review | 1 to 2 weeks (needs a Mac and an Apple Developer account) |
| Email provider | 1 day |
| Studio seats (100 in code, 200 in your price list) | 1 hour |
| Legal pages | Text, after the operator decision |
| **Total** | **About 3.5 to 4.5 weeks** |

- **Hosting:** the console is a static bundle. The website is already on Netlify, which can host the console too, if unknown paths rewrite to `/index.html`. Free-tier limits were not checked this session.

## 5. What you're not building, and why

| Feature | Why it feels important | Why it waits | Revisit when |
|---|---|---|---|
| Health Connect / Apple Health | Solo competitors have it | Logging works without it; adds a consent scope | 10 store reviews ask for it |
| Client billing | Trainer rivals sell it | Trainers bill some other way today | 20 paying trainers ask |
| AI meal scan or plan generation | Rivals market it | Health-advice liability; no evidence your users want it | Solo users ask unprompted |
| Lifetime Pro | Hevy and Strong offer it | Hurts recurring revenue before you know churn | 100 subscribers and 6 months of churn data |
| Find-a-coach directory | Links both audiences | Needs 50 trainers to be worth opening | 50 activated trainers |

## 6. Launch criteria

**Must work:**
- [ ] The app is public on Play in DE and EN with real screenshots.
- [ ] iOS is either in TestFlight, or every page says "Android only".
- [ ] A solo user can register, log a workout and a meal, and see both on the progress screen. *Verified in the browser on 2026-10-22.*
- [ ] A Cycle plan with a rest day syncs: a second device and the trainer see its exercises and sets (D1).
- [ ] A new account shows no weight progress until the first weigh-in (D2).
- [ ] The paywall shows the price with its period, the trial and the legal links, and those pages exist.
- [ ] The console is reachable; invite, assign, set targets and check-in all work.
- [ ] A trainer's trial starts with a card, and the price shown includes VAT.
- [ ] Account deletion works from the app.

**Can be rough:**
- the tablet layout;
- the English website;
- the console's dark mode not following the phone.

**Test with the first users:**
- solo: do they come back in their second week?
- trainers: do they open the second check-in?
