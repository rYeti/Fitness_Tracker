<!-- /mvp-scope · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# MVP scope: ForgeForm

ForgeForm is past an MVP:
- an app and a full API (.NET 10 since November);
- version 1.0.2 at build 45;
- the console and website hosted at `app.forgeform.de` and `forgeform.de`.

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
| **A web app that keeps its data (W1)** | Both | **Must have (gap, new)** | The web app is the iPhone route for clients and solo users. Since 23 November it can't store its database |
| **iOS app** | Both | **Must have (gap)** | The web app is the stopgap until then |
| **Public Play Store listing with screenshots in DE and EN** | Solo | **Must have (gap)** | The listing text exists; the app is still on the internal track |
| Hosted console URL | Console | Done | `app.forgeform.de` |
| Invite by link | Both | Done | Saves the client typing a 12-character code |
| Health Connect / Apple Health | Solo | Won't have yet | Expected, but not needed to log a workout and a meal |
| Client billing | Console | Won't have | Big and legally heavy |
| Lifetime purchase | Solo | Won't have | Revisit after 100 subscribers |
| Branded app, studio accounts, automation, AI | Console | Won't have | No evidence anyone needs them first |
| "Find a coach" directory | Both | Won't have | Needs trainers first |

## 2. MVP definition

- **Solo:** a gym-goer can install ForgeForm, log today's workout and scan today's lunch in under 5 minutes, and see both on one progress screen by the end of the week.
- **Console:** a trainer can invite a client, assign a programme and set targets in under 15 minutes, and read that client's first pre-filled check-in a week later.

Gaps that stand between that and today. October's D1 (sync) and D2 (invented weights), the hosted console and the legal pages are done. The rerun (`founder/feature-check.md`) added the first item:
1. **W1:** the web app's database outgrew the browser's storage, so in a browser nothing saves and synced data never appears;
2. a public store listing;
3. iOS;
4. an email sender on your own domain;
5. the legal items before web Pro can be sold (`docs/web-pro-billing.md` §6).

## 3. User flows

**Solo**
```
Step 1: Finds ForgeForm in Play Store search, or on forgeform.de/app with an iPhone (60 s)
Step 2: Registers, consents to health data, 3-page profile gives a calorie target (60 s)
Step 3: Logs a workout from a built-in plan, scans a barcode for lunch (2 to 3 min)
Step 4: After 1 to 2 weeks the progress screen shows weight, calories and lifts together (value)
Step 5: Hits the 90-day history limit or wants personal bests: starts the 2-week trial (conversion)
```

**Console**
```
Step 1: Trainer registers as "Coaching clients" in the browser (60 s)
Step 2: Sends an invite link; the client installs, or opens the web app, and joins (3 to 5 min, client side)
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
| W1: move the web database out of `localStorage` (drift offers IndexedDB storage and a WASM database), mark a seed done only once it is saved, show a sentence instead of the exception, and add a browser test that reloads after first sign-in | 2 to 3 days |
| Play production listing: 8 screenshots in DE and EN, data-safety form, content rating (the text exists) | 1 to 2 days |
| iOS: signing, privacy strings (already added), App Store listing, review | 1 to 2 weeks (needs a Mac and an Apple Developer account) |
| Email provider on your own domain | 1 day |
| Studio seats (100 in code, 200 in your price list) | 1 hour |
| Web Pro legal items: withdrawal function, German order button, processors in the privacy policy, lawyer's review | Mostly outside code |
| Small copy: "1 Sets"; roster grid cards announced as buttons | 0.5 day |
| **Total** | **About 2.5 to 3.5 weeks**, most of it iOS |

Done since October: D1 to D4, D9, console hosting, legal pages, invite links, the barcode scanner in a phone's browser.

- **Hosting:** done. Website and console run on one Dokploy server (`docs/web-hosting-dokploy.md`); the API stays on Cloud Run.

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
- [ ] A solo user can register, log a workout and a meal, and see both on the progress screen. *Fails in a browser today (W1); worked in October.*
- [ ] In a fresh browser profile, a new plan survives a reload and a client's synced history appears (W1).
- [x] A Cycle plan with a rest day syncs: the trainer sees its sets (D1). *Verified 2026-11-27.*
- [x] A new account shows no weight progress until the first weigh-in (D2). *Verified 2026-11-27.*
- [ ] The paywall shows the price with its period, the trial and the legal links. The pages now exist on `forgeform.de`; a lawyer has not reviewed them yet.
- [x] The console is reachable at `app.forgeform.de`; invite (link and code) and custom check-in questions verified 2026-11-27.
- [ ] A trainer's trial starts with a card, and the plan screen shows the Stripe price. As a Kleinunternehmer (decided 12 Nov) you charge no VAT, so that price is final and invoices carry the §19 UStG note.
- [ ] Account deletion works from the app.

**Can be rough:**
- the tablet layout;
- the English website;
- the console's dark mode not following the phone.

**Test with the first users:**
- solo: do they come back in their second week?
- trainers: do they open the second check-in?
