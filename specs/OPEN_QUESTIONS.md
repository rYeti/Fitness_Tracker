# Open questions

Collected from every spec on 2026-11-22. Each one is something the code and docs couldn't
answer, or where they disagree. When you answer one, write the answer into the spec it names
(as a requirement or a fact), delete it here and in the spec's §9.

Grouped by what an answer unblocks, most urgent first.

## A. Code and docs disagree — which is right?

| ID | Question | Spec |
|---|---|---|
| Q-SHELL-1 | CLAUDE.md says only **web** trainers land in the console (others go via Settings). `PostAuthHome` and `docs/onboarding-and-roles.md` send a trainer to the console on **every** platform. Which is intended? (The spec follows the code.) | 10 |
| Q-LIC-1 | Studio seats: code has **100**, `PRODUCT.md` says you said **200**. | 09 |
| Q-PREM-1 | Paywall says "Unlimited custom foods (free: up to 10)", but **no limit is enforced**. Enforce 10, or drop the line? | 08, 12 |
| Q-PREM-2 | Paywall lists "Export workout data (CSV)" as **Pro**, but Settings' export is **free for everyone**. Which is meant? | 08 |
| Q-PREM-3 | Rest timer is behind `PremiumGate` but **not on the paywall list** (breaks the CLAUDE.md paywall rule). Add it, or ungate it? | 08 |
| Q-CON-1 | `AlertCount` on the dashboard KPIs is **never computed** (always 0). What's an alert (low adherence, plan running out, missed check-in…), or remove the field? | 24 |
| Q-CON-2 | CLAUDE.md names `trainer-console-spec.md` as the full console spec; **it isn't in the repo**. Removed, or elsewhere? (If removed, CLAUDE.md could point at `specs/` instead.) | 24 |
| Q-AUTH-2 | CLAUDE.md says "JWT/OAuth/RBAC in place", but there is **no OAuth/social sign-in**. Planned, or drop "OAuth" from the description? | 02 |
| Q-OPS-2 | `PRODUCT.md` says the website domain is undecided; hosting serves `forgeform.de`. Final? | 28 |

## B. Product and business decisions

| ID | Question | Spec |
|---|---|---|
| Q-LIC-2 | Trainer plan currency and billing period (euros, monthly?). | 09 |
| Q-LIC-3 | Premium quotas are enforced only in the app. Ever server-side, or is that permanent? | 09 |
| Q-PREM-4 | Is RevenueCat web billing live in production, or waiting on the legal duties in `docs/web-pro-billing.md` §6? | 08 |
| Q-DEMO-1 | Should "exercise demo videos" (paid licence only) be on the trainer plan comparison? | 23 |
| Q-CHECK-1 | Can a client submit a check-in late, and for how long? | 22 |
| Q-GYM-1 | CSV import ignores Week/Day/Workout/Sets/Reps. Build workouts from them, or stay exercise-only? | 14 |
| Q-WEIGHT-1 | Is lb support wanted (weigh-ins are kg only)? | 15 |
| Q-BUILD-1 | Which "not here yet" builder items (`docs/trainer-workout-builder.md` §5) are still wanted? | 26 |
| Q-PUSH-1 / Q-OPS-1 | Is a native iOS app (App Store pipeline, APNs) planned, and when? | 07, 28 |

## C. Legal and privacy

| ID | Question | Spec |
|---|---|---|
| Q-LEGAL-1 | Who is the legal operator (name and address for the Impressum)? | 03 |
| Q-LEGAL-2 | Export covers device data only (not chat, check-ins, photos, avatar). Enough for GDPR Art. 15/20, or add a full server-side export? | 03 |
| Q-LEGAL-3 | Which items on `docs/legal-compliance-eu-de.md`'s "what's missing" list are still open? | 03 |
| Q-FOOD-2 | The web app calls **Open Food Facts directly** from the browser. Is it named in the privacy policy as a recipient, or should search go through the API? | 12 |
| Q-PHOTO-1 / Q-REL-1 | Should the sharing-consent text tell the client the trainer sees their **whole history**, photos included? | 17, 21 |
| Q-PHOTO-2 | Orphaned photo uploads stay until account deletion. Add a sweep (cost, data minimisation)? | 17 |

## D. Engineering follow-ups

| ID | Question | Spec |
|---|---|---|
| Q-DB-1 | Meal templates live in SharedPreferences with their own dirty flag, outside drift's triggers. Keep, or move into drift? | 05 |
| Q-FOOD-1 | Three write paths still compare meal categories with `==`. Convert to the category fold (may merge rows), and when? | 12 |
| Q-CHAT-1 | Move the chat key derivation to HKDF and bind message ids as AAD (`EncryptionVersion` 2)? | 19 |
| Q-CHAT-2 | The sender's own other devices aren't key-pinned. Accept, or close? | 19 |
| Q-NET-1 | When do the TLS pins need review, and who owns the reminder? | 04 |
| Q-AUTH-1 | Is the reset App Link live (`RESET_LINK_URL` set), or pending? | 02 |
| Q-GYM-2 | What exactly does the FitNotes import create? No doc describes it. | 14 |
| Q-PROG-1 | Keep the Progress tab as one ~1 600-line view, or split it by tab? | 18 |
