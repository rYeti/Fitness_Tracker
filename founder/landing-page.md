<!-- /founder:landing-page · 2026-10-05 · input: coach landing page for the ForgeForm Trainer Console, using founder/pricing-strategy.md (third pass) -->

# Landing page: ForgeForm for coaches

Assumption: the page is for trainers, because `founder/pricing-strategy.md` puts the money there. Trainees get their own page later.
Assumption: the live page is German. Copy below is English for review, with the German hero and call to action at the end.
Assumption: there is no `founder/persona-gen.md` or interview file, so the pains below are hypotheses. Replace them with your coaches' own words once you've talked to 5 of them.
Assumption: prices are the proposals in `founder/pricing-strategy.md`, not yet live in Stripe.

## 1. Hero

**Headline:** See every client's training and nutrition in one place

**Subheadline:** For personal trainers and online coaches. Your clients log workouts and meals in the ForgeForm app; you plan, review and message them from your browser.

**Button:** Start coaching 3 clients free

**Proof line:** `[Number of coaches or clients using ForgeForm]`. Until you have one: "Free for up to 3 clients. No card needed."

## 2. Problem

**Headline:** "My clients' data is spread across four apps and a WhatsApp chat"

- "Training is in one app, food is in MyFitnessPal, and check-ins come as screenshots. **I spend my evenings copying numbers instead of coaching.**"
- "I only find out a client skipped three sessions when they tell me on a call. **By then the week is already lost.**"
- "Nutrition is half of what I sell, but **my training app charges extra for it**, or doesn't do it at all."

## 3. Solution

**Headline:** One app for your clients, one screen for you

**Every session, as it happened**
Each set your client logs shows up in your console with weight, reps, RPE and their notes. You review the session, not their memory of it. Updates arrive within seconds of a client saving, with no refresh needed.

**Nutrition included, not an add-on**
See calories, protein, carbs and fat for each day, a 7-day trend and every meal. Pin the vitamins and minerals you care about for each client. Food data comes from the German BLS database and barcode scans.

**Know who's slipping this week**
Your roster shows attendance and adherence for every client at a glance. Message them from the same screen, with photos, video and voice notes, before a missed week becomes a lost month.

## 4. How it works

1. **Create a trainer account.** Choose "For clients" when you sign up.
2. **Invite a client.** Create an invite code in the console and send it however you like.
3. **They join.** Your client enters the code under "Join a trainer" in the ForgeForm app.
4. **Build their week.** Write their plan in the workout builder; their logs appear in your console as they train.

## 5. Social proof

Stage: early. You have an app in use and no published coach results yet. Recommended proof, in order:

1. Results from your first 5 to 10 coaches: clients retained, check-in time saved. Only with their numbers and permission.
2. Two short quotes from founding coaches (see `founder/pricing-strategy.md`, "Founding-coach offer").
3. A screenshot of the real console with an anonymised client.

Testimonial slots:

- `[Quote from an online coach with 10 to 30 clients: how long their weekly check-ins took before and after, and which tools they dropped]`
- `[Quote from a personal trainer in a gym: how seeing nutrition next to training changed one client's result, with the number]`

## 6. Pricing preview

| | Free | Solo | Pro | Studio |
|---|---|---|---|---|
| Clients | 3 | 10 | 30 | 100 |
| Per month (net of VAT) | €0 | €49 | €99 | €199 |
| ForgeForm Pro for your clients | No | Yes | Yes | Yes |

"Billed yearly: 2 months free." Mark Pro "Most coaches".

**Is it worth it?** "€49 a month for 10 clients. That's less than one client pays you."

## 7. FAQ

**Do my clients have to pay?**
No. On any paid plan, every client you invite gets ForgeForm Pro at no cost while they're with you. On the free plan they use the free app, which covers logging training and food.

**Who can see my clients' data?**
Only you, and only for clients who accepted your invite. Chat is end-to-end encrypted, so not even ForgeForm can read your messages. Our servers run in Frankfurt `[confirm the database region before publishing]`.

**What happens if I stop paying, or go over my client limit?**
Nobody is removed and nothing is deleted. Going over your limit only stops new invites. If a payment fails you keep full access for 14 days, then the console becomes read-only until you pay, with every client and plan still there.

**Does it work on iPhone?**
You run the console in any browser. Your clients use the ForgeForm Android app from Google Play, or ForgeForm in their phone's browser on iPhone `[update when the iOS app ships]`.

**Is it in German?**
Yes. The console and the client app are fully in German and English, and food data comes from the German BLS database, with German food names.

## 8. Final call to action

**Headline:** Your next check-in could already be on one screen

**Button:** Start coaching 3 clients free

**Risk reversal:** "Free for up to 3 clients, no card needed. Paid plans start with a 14-day trial." Only say "cancel anytime" if your Stripe portal is set to allow it (`docs/trainer-licensing.md`, "Customer portal").

## 9. SEO metadata (German page)

- **Title (54 characters):** Online-Coaching-Software für Trainer: Training & Essen
- **Meta description (158 characters):** Sieh Training und Ernährung deiner Kunden auf einem Bildschirm. Trainingspläne, Chat und Nährwerte in einer App. Bis zu 3 Kunden kostenlos, keine Karte nötig.
- **Keywords:** online coaching software, personal trainer app, trainingsplan app für trainer

## German hero and call to action

**Headline:** Training und Ernährung aller Kunden auf einem Bildschirm

**Subheadline:** Für Personal Trainer und Online-Coaches. Deine Kunden tragen Workouts und Mahlzeiten in der ForgeForm-App ein; du planst, prüfst und schreibst ihnen im Browser.

**Button:** 3 Kunden kostenlos betreuen

**Risk reversal:** Bis zu 3 Kunden kostenlos, keine Karte nötig. Bezahlte Pakete starten mit 14 Tagen Testphase.

## Before you publish

- **Clients can't leave a trainer from the app.** The API supports it (`DELETE api/TrainerClient/{relationshipId}`), but the only route in the app is deleting the account. Add a "Leave trainer" button before a privacy page promises clients control.
- **Check every claim against the live app:** "within seconds" (the console refreshes a pane about a second after a change), "for each client" pins (a Pro-tier feature), and the free trainee app's limits.
