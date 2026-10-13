<!-- /mvp-scope · 2026-10-13 · input: (empty; features inferred from the repo, focus from founder/product-brief.md and founder/validate-idea.md) -->

# ForgeForm MVP scope

Assumption: most features below already exist, so this scope decides what gets launch work, not what gets written:
- **Must have:** has to work perfectly on day one. Test it and fix it before anything else.
- **Should have:** ships as it is, with no new work until weeks 2 to 4.
- **Won't have:** frozen. It stays in the app, but gets no new work, no polish and no place in demos or marketing.

Assumption: the launch is trainer-led, with non-trainers arriving as clients first (`founder/validate-idea.md`).

## 1. Feature triage

| Feature | Category | Reasoning |
|---|---|---|
| Offline workout log with sync | Must | It's the daily action, and a log that loses one set loses the user |
| Food and macro diary | Must | Training and food in one app is the only thing Hevy can't match |
| Invites, roster and Stripe licence | Must | No invite means no client, and no licence means no revenue |
| Workout builder with programme assignment | Must | A trainer who can't hand out workouts has no reason to open the console |
| Trainer Console on a public web host | Must | Not built. Trainers can only reach the console from the phone app's Settings, so nobody can be sent a demo link |
| German UI | Must | The whole position is German-first, so every new string ships in both languages |
| Trainer-set nutrition targets | Should | The trainer can already read the food log without targets. Targets make it faster, not possible |
| Chat (text and photos) | Should | Trainers will keep WhatsApp at first anyway. Win them on programmes and food, then on messages |
| Auto-filled weekly check-in | Should | A strong demo moment, but the trainer can read the same numbers from the logs |
| Push notifications | Should | Chat works without them, just more slowly |
| Consumer Pro paywall | Should | Revenue at launch comes from trainers. Consumer Pro matters once non-trainers arrive |
| Session review | Should | Useful once a client has weeks of history. Day one has none |
| iOS App Store release | Should | No iOS workflow exists. iPhone clients can use the web app until it does, but it's the first build after launch |
| Body measurements | Won't | Clients rarely measure weekly, and the scale already gives a trend |
| Progress photos | Won't | The chat already carries photos |
| Exercise demo videos | Won't | The exercise catalogue covers the common lifts |
| Micronutrients and nutrient pins | Won't | No trainer chooses a tool over vitamin C |
| Video, voice and document attachments in chat | Won't | Photos and text cover what a first client sends |
| Trainer-sent meal templates | Won't | Targets plus the food log prove the nutrition idea first |
| CSV export and weight and calorie correlation chart | Won't | These are Pro extras for power users who don't exist yet |
| Native desktop builds (Windows, macOS, Linux) | Won't | The browser is the trainer's workstation, and the web console covers it |

That's 6 Must, 7 Should and 8 Won't, out of 21.

## 2. MVP definition

**A trainer can invite a client and see that client's first logged workout and meal in the web console, in under 10 minutes.**

The features that make it possible:
1. Trainer Console on a public URL
2. Invites, roster and Stripe licence
3. Workout builder with programme assignment
4. Offline workout log with sync
5. Food and macro diary
6. German UI

A non-trainer gets the same value from features 4 to 6 on their own: one log for training and food.

## 3. User flow

```
Step 1: Trainer opens [console URL] and registers as a trainer
Step 2: Trainer taps Invite and sends the code by WhatsApp
Step 3: Client installs ForgeForm and registers with the code
Step 4: Client logs today's workout or a meal
Step 5: Trainer sees it in the console; the 4th invite prompts the Solo trial
```

Step 3 can run past 60 seconds on a slow download. Make the invite a link that opens registration with the code already filled in (section 4), so the client never has to type it.

A non-trainer skips steps 1, 2 and 5: install, register, log.

## 4. Technical scope

**Build vs. buy.** Everything below is bought already. Keep it that way.

| Need | Use | Status |
|---|---|---|
| Auth | Own JWT with refresh, as built | Done |
| Trainer payments | Stripe | Built. Live mode not set up yet |
| Consumer payments | RevenueCat over the stores | Done |
| Files | Cloudflare R2 | Done |
| Push | Firebase Cloud Messaging | Done |
| Lifecycle email | Brevo (`founder/email-sequence.md`) | Should, not Must |

**Stack.** No change: Flutter for the app and the web console, ASP.NET Core on Cloud Run, Postgres. Rewriting anything before launch is the riskiest thing you could do.

**Remaining build time for Must items** (one developer, estimates):

| Work | Days |
|---|---|
| Host the web bundle, set `WEB_ORIGIN` for CORS, add a deploy step to `web.yml` | 1 |
| Stripe live mode: products, prices, portal limited to paid-to-paid switches (`docs/trainer-licensing.md`) | 1 |
| Sync pass: re-run the duplicate and lost-set cases from `docs/` on two phones and the browser | 3 |
| Invite link opens straight into registration with the code filled in | 1 |
| Play production release: German listing, data safety form, promote from internal | 1 to 2 |
| **Total** | **7 to 8 days** |

**Hosting the console.** Use Cloudflare Workers static assets. Static asset requests are free and unlimited, and `not_found_handling = "single-page-application"` serves `index.html` for unknown paths, which is the rewrite `CLAUDE.md` requires ([Cloudflare docs](https://developers.cloudflare.com/workers/static-assets/billing-and-limitations)). The free plan allows 20,000 files per version, with a 25 MiB limit per file ([Cloudflare changelog](https://developers.cloudflare.com/changelog/post/2025-09-02-increased-static-asset-limits/index.md)). A Flutter web build is well inside that. You already use Cloudflare for R2.

The alternative is Firebase Hosting, since you already use Firebase for push. Its free plan gives about 10 GB of storage and 10 GB of transfer a month ([DEV Community](https://dev.to/androve2k/spark-vs-blaze-the-firebase-pricing-guide-i-wish-id-read-sooner-onb), third-party). Cloudflare wins because transfer is unmetered.

## 5. What you're not building, and why

**1. iOS App Store release (beyond the web fallback)**
- **Why it feels important:** many clients carry iPhones.
- **Why it can wait:** an iPhone client can log in the browser today, and the first 10 trainers can be chosen for Android-heavy rosters.
- **Revisit:** when 3 trainers say an iPhone client refused the web app.

**2. Native desktop apps**
- **Why it feels important:** they're already compiled, and they look professional.
- **Why it can wait:** trainers work in a browser, and every desktop target is one more thing to test per release.
- **Revisit:** when a paying trainer asks for one by name.

**3. Exercise demo videos**
- **Why it feels important:** they're a Trainerize-style premium feature.
- **Why it can wait:** no trainer has said a demo video would make them switch.
- **Revisit:** at 25 paying trainers, if 5 or more ask.

**4. Micronutrients and nutrient pins**
- **Why it feels important:** they're deep, and nobody else has them.
- **Why it can wait:** trainers coach calories and protein. Vitamins are a sales slide, not a reason to buy.
- **Revisit:** when a dietitian, not a trainer, wants to pay.

**5. Lifecycle email automation**
- **Why it feels important:** activation emails lift conversion.
- **Why it can wait:** with 10 trainers, you can write to each one by hand, and learn more doing it.
- **Revisit:** at 30 trainer signups a month, which is when manual emails take more than an hour a week.

## 6. Launch criteria

**Must work:**
- [ ] The console loads at its public URL in Chrome and Safari, a deep link survives a refresh, and sign-in works.
- [ ] A trainer registers, invites, and a client redeems on Android and on the web.
- [ ] A workout logged offline syncs once back online, with no lost or duplicated sets across two devices.
- [ ] A meal logged at 23:30 Berlin time shows on the right day in the console (`ClientDayWindow`).
- [ ] A live Stripe checkout for Solo makes the licence Solo, and the clients show Pro.
- [ ] The Play production listing is live in German with a completed data safety form.
- [ ] Account deletion removes the user's data and photos, and the privacy policy covers health data.

**Can be broken or ugly:**
- The console at tablet widths
- Native desktop builds
- English screenshots in secondary store listings

**The one thing to test with the first 10 users:** do coached clients log food, not just workouts? The target is at least 3 of every 6 clients logging food on 7 of 14 days (`founder/validate-idea.md`, experiment 2). If they don't, the nutrition half of the product is a feature nobody uses, and the position against Hevy disappears.
