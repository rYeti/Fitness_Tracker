<!-- /landing-page · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Landing page copy: ForgeForm

There are two pages:
- **Part A** is the app for solo users. `forgeform.de/app` now exists (`website/app.html`, English and German) and follows this copy closely. Use Part A for the Play Store listing and to check that page.
- **Part B** is the trainer page in `website/`. Three of its four corrections are still open.

Assumption: prices are 6.99 EUR a month or 49.99 EUR a year, as recommended in `founder/pricing-strategy.md`. Today's price is 4.89 a month. Use whichever is live.
Correction carried into both pages: **there is no App Store app.** iPhone users are sent to the web app in Safari, and `website/` already says so.

## Part A: the ForgeForm app (solo users)

### 1. Hero

- **Headline:** Track your training and your food in one app
- **Subheadline:** For people who lift and count calories. Log sets, scan barcodes, and see weight, calories and strength on one screen. In English and German.
- **Button:** Start logging free
- **Proof line:** `[Play Store rating and number of ratings, once you have 20 or more]`. Hide it until then.

### 2. Problem

**Headline:** Your calories are in one app and your lifts in another

- "**Neither app knows about the other.** I check my weight in one and my bench in the other, and guess."
- "**The barcode scanner is behind a paywall** in the big calorie app."
- "**I paid for two subscriptions** to track one goal."

(Persona phrasing, to replace with interview quotes.)

### 3. Solution

**Headline:** One log for the gym and the kitchen

**See if the diet is working**
Weight, calories and every lift share one progress screen. Free for the last 90 days; Pro keeps your whole history.

**Log a set in seconds**
873 exercises in English and German, plans of 4 to 12 weeks, a rest timer. Switching from FitNotes? Import your history.

**Find German food, not just barcodes**
7,140 verified foods from the German federal food database (BLS), plus barcode scanning on your phone. Meal templates and calorie and macro targets are in the free app. No ads.

### 4. How it works

1. **Install and set your goal.** Three short screens give you a starting calorie target.
2. **Pick a plan or start empty.** Choose from the exercise library and log your first workout.
3. **Scan your next meal.** Scan the barcode, set the grams, done.
4. **Check Sunday's progress.** Your weight, calories and lifts are side by side.

### 5. Social proof

Stage: pre-launch. Show the privacy commitments and the "no ads" promise until real reviews exist. Don't use stars you don't have.

- `[Review from a lifter who moved from two apps to one: what they stopped doing]`
- `[Review from someone cutting weight: how they used the calories-versus-weight chart]`

### 6. Pricing preview

**Free:**
- workouts;
- barcode scanning;
- targets;
- 1 plan;
- 3 meal templates;
- 90 days of charts;
- progress photos.

**Pro: 4.17 EUR a month, billed 49.99 EUR a year, or 6.99 EUR monthly.** Pro adds:
- all-time history;
- personal bests;
- unlimited and year-long plans;
- vitamins and minerals;
- body measurements;
- an adaptive calorie estimate.

The annual plan starts with a 2-week free trial.

**Is it worth it?** Training and nutrition together, for about what one of the big apps charges for half.

### 7. FAQ

**Is the free version actually usable?**
Yes. Logging workouts and food, barcode scanning and your targets are free, with no ads. Pro is for deeper history and analysis.

**Is there an iPhone version?**
Not in the App Store yet. On an iPhone, ForgeForm runs in Safari from your Home Screen. `[Planned iOS date, once decided]`

**What happens to my health data?**
It is stored on servers in Frankfurt and used only to run the app. Nothing is sold or shown to advertisers. You consent before anything is processed, and you can delete your account and everything in it from Settings.

**Can I bring my old workouts?**
Yes, from a FitNotes export. Other imports are `[planned / not planned]`.

**What if I get a coach later?**
Open the invite link your coach sends you. Your history stays (checked in the browser: plan, session, sets and weigh-in carried over), and your coach sees only what you share while you work together.

### 8. Final call to action

- **Headline:** Stop guessing whether your diet is working
- **Button:** Start logging free
- **Risk reversal:** Free forever for the basics. Pro's annual plan starts with a 2-week trial, cancellable in the store.

### 9. Store listing and SEO

- **Play title (30 characters):** ForgeForm: Gym & Kalorien
- **Short description (80):** Training und Ernährung in einer App. Barcode-Scanner gratis, keine Werbung.
- **Title tag:** ForgeForm: workout log and calorie counter in one app
- **Meta description:** Log workouts and scan food in one app. Weight, calories and lifts on one screen. Free barcode scanner, no ads, in English and German.
- **Keywords:** Trainingsplan App mit Kalorienzähler · workout and calorie tracker app · Kalorienzähler ohne Werbung

**Before sending anyone to the iPhone steps:** the page's iPhone route ("Open app.forgeform.de in Safari") and its coach promise ("everything you have logged comes with you") both run through the web app. Since 23 November that app can't store its database, so a new user's plan doesn't save and a coached client's history doesn't appear (W1 in `founder/feature-check.md`). Until W1 is fixed, swap the iPhone button for "iPhone: coming soon, leave your email" or take it down. October's D1 and D2, which contradicted the hero, are fixed.

## Part B: trainer page corrections (`website/`)

The October copy stands, with four changes. Status on 27 November:

1. **Done:** the page now says Android, with iPhone coming, and the browser route has its own page.
2. **Open: pricing table.** The page still shows Solo 59 and Studio 200 clients, while the code grants Studio 100:
   - Solo 49 (was 59);
   - Studio 100 clients (was 200);
   - per-seat line: "At 10 clients, Solo costs 4.90 per client, and each gets Pro (49.99 a year on its own) included."
3. **Open: a new FAQ entry,** "My client already uses ForgeForm": "They open your invite link in the app they already have. Their history stays, so your first check-in already has their past weeks."
4. **Open: SEO.** Add the keyword "Online-Coaching Software DSGVO".

The headline ("Coach every client's training and nutrition from one screen"), problem, solution, social-proof placeholders and final call to action stay as written.
