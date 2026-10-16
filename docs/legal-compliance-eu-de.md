# Legal compliance: where ForgeForm stands against EU and German law

This is a review of the repository against the rules that apply to a fitness
app and trainer console offered to people in Germany. It covers data protection
(GDPR, BDSG), device storage and the "cookie banner" question (TDDDG), the
provider identification (DDG, the old Impressum duty), consumer contract law
(BGB), prices (PAngV), accessibility (BFSG), and a handful of rules that turn
out not to apply. It was written from a read of the code, workflows and docs at
the commit that introduces this file. Line references point at that commit.

**This is not legal advice.** It is an engineer's map of where the code and the
law meet. Its job is to make a lawyer's or a text generator's job short, and to
say which gaps are code changes. Before launch, have the legal texts drafted or
checked by a lawyer, or use a maintained generator (eRecht24, Trusted Shops,
IT-Recht Kanzlei). These are the tools German small businesses normally use for
this, and the reason is §5 below: these rules are enforced by competitors' lawyers,
not only by regulators.

---

## 1. Why none of this showed up before

Every other document in `docs/` is about a defect that a test could have caught
in principle and didn't. This one is different. **None of these gaps can fail a
test, because the law isn't in the code.** A registration screen with no consent
checkbox compiles. A web bundle that fetches a font from Google boots fine (the
e2e suite even *allows* it on purpose: `e2e/tests/app-boot.spec.ts:46-48` filters
`fonts.gstatic.com` out of the error list). A Stripe checkout without tax
collection takes payments. The only way to catch these is to read the product
against a checklist, which is what this document does.

The shape of the mistake is the one CLAUDE.md warns about everywhere else:
*a thing that works is not the same as a thing that is right.* Here "right" is
defined outside the repo, in statutes, so it has to be written down inside the
repo, or nobody will ever trip over it.

---

## 2. The short version

| Pri | Area | Gap | Where | Fix is |
|---|---|---|---|---|
| P0 | Impressum (§5 DDG) | None anywhere | app, web console, website | text + links |
| P0 | Privacy policy (Art. 13 GDPR) | Missing most required content; English only; not linked before login | `privacy-policy.html`, `settings_screen.dart:1254-1274` | text + links |
| P0 | Health data (Art. 9 GDPR) | ~~Processed without explicit consent; nothing recorded~~ **Fixed, §17.2** | `register_screen.dart`, `RegisterRequestDto.cs`, `User.cs` | code |
| P0 | Sharing with a trainer | ~~Disclosure names 3 of ~8 categories; no way to revoke in the app~~ **Fixed for new joins, §17.3**; relationships made before it were never asked, §18.1 | `intl_en.arb:2481`, `TrainerClientController.cs:185-193` | code + copy |
| P0 | Third-party requests on web | ~~Google Fonts and jsDelivr contacted at boot, before any consent~~ **Fixed, §17.1** | `app-boot.spec.ts:42-48` | code |
| — | Cookie banner | **Not needed** once the line above is fixed | §4 | nothing |
| P1 | Trainer plans (Stripe) | No AGB, no withdrawal notice, no cancellation button, no VAT collection, no price before checkout | `TrainerLicenceService.cs:52-73`, `licence_screen.dart:352-359` | decision + code |
| P1 | Premium paywall (IAP) | Button wording; no billing period; no links to terms/privacy | `paywall_screen.dart:330-352` | copy |
| P1 | Account deletion | Doesn't cancel Stripe or tell RevenueCat; warning understates scope; no web deletion URL | `AuthService.cs:135-187`, `intl_en.arb:1408` | code |
| P1 | Minimum age | 13, client side only; should be 16, enforced by the API | `register_screen.dart:97-103` | code |
| P1 | Right of access (Art. 15/20) | Export covers only the device's local DB | `data_exporter.dart` | code or process |
| P1 | Retention (Art. 5(1)(e)) | Tokens, device tokens, ended chats never purged | §9 | code |
| P1 | Processors (Art. 28) | Transactional email through a personal Gmail account | `GmailApiEmailService.cs` | account change |
| P1 | Security (Art. 32) | ~~Plaintext reset tokens; no session revocation on password change; no HSTS/headers; Android backup on~~ **Fixed, §17.4** (items 1–5 of §10; 6 and 7 remain) | §10 | code |
| P2 | Wellness vs medical | No "not medical advice"; adaptive calorie target has no floor | `adaptive_tdee_service.dart` | copy + code |
| P2 | Data minimisation | Sender name in plain text via FCM; personal email in OFF User-Agent | `PushNotificationService.cs:52-71`, `service_locator.dart:24-28` | code |
| P1 | Informed consent (Art. 7, 13) | The three consent screens link no privacy policy, and the policy describes none of what they ask | §18.2 | text + links |
| P2 | Open Food Facts on web | The browser sends searches and barcodes to OFF directly; the boot test can't see it | §18.3 | policy text, or proxy |
| P2 | Accessibility (BFSG) | Probably exempt (micro-enterprise); `user-scalable=no`, no `lang` | `web/index.html` | code |

P0 is what a competitor's lawyer would send an *Abmahnung* for, or what a data
protection authority would act on after one complaint. P1 is a clear obligation
with lower enforcement odds. P2 is hygiene.

---

## 3. Who the operator is decides several answers

A few answers depend on facts the repository can't know. They are listed here
first because each one changes later sections.

1. **Who is the provider?** A private person, a sole trader
   (*Einzelunternehmer*), or a company. The Impressum needs a name and an
   address where legal papers can be served (*ladungsfähige Anschrift*). A P.O.
   box is not enough. If the owner has no business address, a virtual office or
   Impressum service exists for exactly this.
2. **Kleinunternehmer (§19 UStG)?** If yes, no VAT is charged on Stripe sales and
   invoices carry the §19 note. If no, VAT must be collected (§8).
3. **Are trainer plans for businesses only?** This is the biggest single lever
   in the review. See §8.
4. **Headcount and turnover.** Under 10 people and under €2 million a year
   exempts the operator from the accessibility law for services (§12) and from
   the dispute-resolution notice (§14).
5. **Where the Postgres database lives.** The connection string is only a
   secret (`deploy.yml:101`). The privacy policy has to name the host and its
   region. Everything else visible is in the EU: Cloud Run is `europe-west3`
   (`deploy.yml:13`) and R2 is EU-jurisdiction (`Program.cs:334`).

---

## 4. The cookie banner question

The request that started this review asked about a cookie banner. The
answer is that **ForgeForm does not need one today, but it does need to stop
two requests.**

The rule is §25 TDDDG (until May 2024 the TTDSG; the rename changed nothing of
substance). Storing information on a user's device, or reading it back,
needs consent **unless** it is strictly necessary to provide the service the
user asked for (§25(2) Nr. 2). Cookies are only one case; localStorage,
IndexedDB and app storage are the same thing to this law.

What the web build stores:

| Storage | What | Strictly necessary? |
|---|---|---|
| Cookies | **none**: the API sets none, tokens travel as `Authorization: Bearer` | — |
| localStorage via `flutter_secure_storage` | access/refresh token, chat private key (`secure_token_storage.dart`, `chat_key_vault.dart:30`) | yes: being signed in, reading your own chat |
| localStorage via drift `WebDatabase` | the whole local database (`app_database_connection_web.dart:5`) | yes: the app is offline-first, this *is* the data |
| localStorage via `shared_preferences` | user id, role flags, locale, settings | yes |

All of that is the service itself. None of it tracks anyone. So the storage
needs **no consent**, only a description in the privacy policy.

What does break the picture is that the browser talks to two third parties on
its own, before the user has done anything:

- **`fonts.gstatic.com`.** Flutter web's engine downloads fallback fonts
  (Roboto, Noto) from Google when a glyph isn't in the bundled fonts. The app
  bundles Montserrat and Exo 2 (`pubspec.yaml`), but the fallback still fires;
  the e2e suite knows and tolerates it (`app-boot.spec.ts:46-48`).
- **`cdn.jsdelivr.net`.** `purchases_flutter` loads its web mapping from the CDN
  at start-up (`app-boot.spec.ts:42-45`, CLAUDE.md "Known web constraints"),
  even though premium is never sold in the browser (`access_provider.dart:259`
  returns early on web).

Each request hands the visitor's IP address to a US company. In January 2022
the Landgericht München I (3 O 17493/20) awarded a visitor €100 for exactly
this with Google Fonts, and a wave of mass *Abmahnungen* followed. The legal
point is not the storage rule above; it is that disclosing the IP has no legal
basis under Art. 6 GDPR when the font could have been served locally.

**Fix, smallest first.**
1. Serve the fallback fonts from our own origin. Flutter's web engine takes a
   `fontFallbackBaseUrl` in its configuration (passed to
   `_flutter.loader.load({config: {...}})` in a custom `flutter_bootstrap.js`).
   Point it at a folder of the Noto/Roboto files shipped with the bundle. Check
   the option name against the Flutter version CI resolves (`web.yml:22`,
   `channel: stable`) before relying on it.
2. Keep RevenueCat out of the web build. A conditional import (the pattern
   already used for `app_database_connection_web.dart` / `_native.dart`) so the
   plugin is never registered on web.
3. Then flip the e2e test: instead of tolerating those hosts, **fail** on any
   request leaving the app's origin and the API. That turns a legal rule into
   a test, which is the only way it will stay true.

After that, no banner. The day anything optional is added (analytics, a crash
reporter, an embedded video, a chat widget), a consent step becomes mandatory
**before** it loads, and "reject" must be as easy as "accept".

One related point for shared computers, the trainer's workstation in
particular: health data sits unencrypted in the browser's localStorage. Signing
out empties it (`sign_out.dart:117`), but closing the tab does not. Say so in the
privacy policy, and consider a hint on the web login screen ("Sign out on shared
computers").

---

## 5. The Impressum (§5 DDG)

Since May 2024 the duty lives in §5 of the *Digitale-Dienste-Gesetz* (it was
§5 TMG before). It applies to any service offered "usually for payment", which a
subscription app is. For editorial content §18 MStV adds a named responsible
person; the app has none worth worrying about.

**Today:** there is no Impressum in the app, in the web console, in
`web/index.html`, or (as far as the repo shows) on `forgefrom.netlify.app`.

**Must contain:** full name (and legal form/representative for a company);
postal address; an email address **and** a second fast way to make contact
(a phone number or a contact form that answers quickly); register entry and
VAT ID if they exist.

**Must be reachable:** "easily recognisable, directly reachable and
permanently available". In practice that means at most two taps from anywhere,
**without signing in**:

- web: the Trainer Console's login screen (`app_router.dart:82` sends signed-out
  web visitors straight to `LoginScreen`, which has no legal links today);
- mobile: the Welcome screen (`welcome_screen.dart:167` links only to the
  homepage) and Settings;
- the Play and App Store listings (both have a field for it);
- the website.

Missing or incomplete Impressum details are the classic *Abmahnung* under
§3a UWG. They cost little to fix and a lot to be caught on.

---

## 6. The privacy policy (Art. 12–14 GDPR)

`privacy-policy.html` is 32 lines. It says honestly what is collected and that
nothing is sold, which is a good start. As a legal notice it lacks almost every
mandatory element:

| Art. 13 requires | Today |
|---|---|
| Controller's name and address | email address only |
| Purposes **and legal basis** for each | purposes only; no Art. 6 or Art. 9 basis |
| Recipients / processors | none named |
| Transfers outside the EU and the safeguard | none |
| How long data is kept | nothing |
| Rights: access, rectification, erasure, restriction, portability, objection, withdrawal of consent | only deletion |
| Right to complain to a supervisory authority | missing |
| Whether providing data is required, and what happens if not | missing |

It also has two defects of its own: the "Data Deletion" heading appears twice
with contradicting content (lines 23–27), and it says "We may collect fitness
data from third-party services you connect (e.g. Google Fit)". No such
integration exists anywhere in `pubspec.yaml` or the manifest. A privacy policy
that describes processing that doesn't happen is wrong in the same way as one
that leaves processing out.

It must be in **German** for German users (Art. 12: "clear and plain
language" means the user's language), and linked before the user hands over
anything. That means from the registration screen, not only from Settings
(`settings_screen.dart:1264`, where the label is also hard-coded English).

**Processors and recipients the policy has to name**, all found in the code:

| Who | What they get | Where | Region |
|---|---|---|---|
| Google Cloud Run | everything the API handles | `deploy.yml:13` | Frankfurt |
| Postgres host | everything stored | `deploy.yml:101` (secret) | **unknown** |
| Cloudflare R2 | chat attachments, progress photos, demo videos | `R2ChatAttachmentStore.cs:31-35` | EU jurisdiction |
| Google Firebase (FCM) | device token; sender name in plain text; encrypted chat body | `PushNotificationService.cs:52-71` | US |
| Google (Gmail API) | recipient email for password resets | `GmailApiEmailService.cs` | US |
| Stripe | trainer billing (Stripe collects card and address itself) | `TrainerLicenceService.cs` | US/IE |
| RevenueCat | user id, purchase and entitlement data | `access_provider.dart:265-268` | US |
| Google Play / Apple | purchases; Apple/Google are the sellers | — | US/IE |
| Open Food Facts | IP, search terms, scanned barcodes, sent by the app directly | `nutrition_repository.dart:45-46,79,109` | France |
| Google ML Kit | barcode scanning on Android (may send usage data) | `mobile_scanner` | US |
| Netlify | website visitors | — | US |
| The client's trainer | see §7 | `TrainerConsoleController.cs` | — |

For the US entries, the safeguard is the EU–US Data Privacy Framework where
the provider is certified (Google, Stripe and Cloudflare are), plus the
Standard Contractual Clauses in their data processing terms.

**Section on device storage.** One paragraph describing §4's table and why it
needs no consent.

---

## 7. Health data and the trainer

### 7a. The data is "special category", so consent must be explicit

Weight, body fat, body measurements, progress photos, food logs with
micronutrients, a check-in's sleep and energy scores, and sex are all
**data concerning health** under Art. 4(15) and Art. 9 GDPR. A fitness tracker
is the textbook case. Processing it is forbidden unless an Art. 9(2) exception
applies. For a consumer app the only one that fits is **(a), explicit consent**.
"Necessary for the contract" (Art. 6(1)(b)) is not an Art. 9 exception.

**Today:** registration (`register_screen.dart`) and profile setup
(`profile_setup_screen.dart`) ask for nothing. Nothing is stored about consent
(`RegisterRequestDto.cs`, `User.cs`). The privacy policy doesn't mention it.

**What "explicit" means in code:**

- a separate, unticked checkbox (not bundled with "I accept the terms"),
  worded specifically: *"I agree that ForgeForm processes the health data I
  enter (weight, body measurements, body fat, photos, food log, check-ins) to
  provide the app. I can withdraw this at any time in Settings."*;
- registration fails without it, enforced by the API, not only the screen
  (the same lesson as `docs/trainer-licensing.md`: the client is a UX guard);
- the API records **when** and **which version** of the text was accepted
  (two columns on `User` suffice: `HealthConsentAt`, `HealthConsentVersion`),
  because Art. 7(1) puts the burden of proof on the operator;
- **withdrawing is as easy as giving** (Art. 7(3)). Withdrawing health consent
  means the app can't work, so in practice it leads to account deletion, and the
  Settings entry can say exactly that.

Existing accounts need the same consent asked once, at their next sign-in.

### 7b. Sharing with a trainer

When a client redeems an invite code, they are shown
`joinTrainerDisclosure` (`intl_en.arb:2481`):

> Your trainer will be able to see your workouts, weight and nutrition.

What the trainer can actually read (`TrainerConsoleController.cs`):
workouts and session history **including the client's own notes**, weight,
**body measurements**, **progress photos, including every photo taken before
the trainer joined** (`docs/trainer-progress-photos.md`, "a new trainer inherits
the whole history"), nutrition with micronutrients, **check-ins** with
sleep/energy and a free-text note, and **chat**. The trainer can also write
targets, plans and meals into the client's data.

Disclosing health data to a third person is its own act of processing and
needs its own explicit consent. So the redemption step should:

1. list every category the trainer will see, including the history;
2. turn the sentence into a checkbox the client ticks;
3. store `ConsentedAt` on the `TrainerClient` row (`AcceptedAt` exists at
   `TrainerClient.cs:26` and could carry it, provided the redemption can't
   complete without the tick).

**Revoking.** `DELETE api/TrainerClient/{relationshipId}`
(`TrainerClientController.cs:185-193`) already sets the relationship to
`Revoked`, and every trainer read already requires `Active`. But no screen in
the app calls it, so a client's only way to stop sharing is to delete their
account. A "Leave trainer" action (with a confirmation, per CLAUDE.md's
destructive-action rule) closes the Art. 7(3) gap with one button and an
existing endpoint.

### 7c. Who is responsible for what the trainer does

The trainer is not ForgeForm's employee. Once a client shares data, the
trainer uses it for their own coaching business, which makes the trainer a
**separate controller** for that use. That is the reading that fits how the
product works, and it needs **trainer terms** saying so: the trainer must keep
client data confidential, use it only for coaching that client, and is
responsible for their own information duties toward clients. The alternative
(ForgeForm as the trainer's processor under an Art. 28 contract) fits a
product where the *trainer* enters client data. Here the client does. Have the
lawyer confirm which model to write down; the code doesn't change either way.

---

## 8. Selling: trainer plans and Premium

Two different sales channels, and the law treats them differently.

### 8a. Premium through Google Play and the App Store

For in-app purchases the store takes the payment, charges the VAT and shows its
own order sheet with the price and an "Abonnieren"/"Subscribe" button, and it
handles refunds and cancellation. But it does not take the whole contract off
ForgeForm's hands. Google's Developer Distribution Agreement makes Google the
developer's *agent* and the merchant of record in the countries it lists, and
says the sale itself is "a contract of sale directly between You and users".
Apple's terms appoint it as the developer's agent or, in some countries, as a
commissionaire selling in its own name; which applies to Germany is worth a
lawyer's minute. So the store's sheet covers most of the order-process rules, and the
duties below stay with ForgeForm. (Check the current country list in the Play
Console; the archived 2019 agreement named the whole EEA.)

What stays ForgeForm's:

- **Button wording on our own screen** (§312j(3) BGB, the "Button-Lösung").
  Today: "Upgraden · €49.99" and "Premium {duration} kostenlos testen"
  (`paywall_screen.dart:330-336`, `intl_de.arb:1296,1322`). Because the
  store's sheet is the binding order button, this is lower risk. But "kostenlos
  testen" on something that converts into a paid subscription is the wording
  courts dislike. "Weiter zum Kauf" / "Weiter zum Testzeitraum" says
  honestly that the next step happens in the store.
- **Billing period next to every price** (PAngV, §5 UWG). The plan cards say
  "Jährlich" but the button price has no "/Jahr". The trial text
  (`paywallTrialThen`, `intl_de.arb:1330`) is good; keep it.
- **Links to terms and privacy on the paywall.** Apple's review guideline
  3.1.2 requires them for subscriptions, and they don't exist today.
- **A "Manage subscription" link** to the store's subscription page
  (RevenueCat exposes `managementURL`). Not a legal duty for IAP, but it's
  what users look for before they complain.

### 8b. Trainer plans through Stripe: ForgeForm is the seller

Here ForgeForm sells directly, from the web, so the full German online-contract
rules apply **if the buyer is a consumer**. That is the key question.

**If any consumer can buy a plan**, ForgeForm needs:

| Duty | Rule | Today |
|---|---|---|
| AGB (terms) shown before ordering | §305 BGB | none |
| Withdrawal notice (*Widerrufsbelehrung*) + model form | §312g, §355 BGB, Art. 246a EGBGB | none |
| Consent + acknowledgment to start before the 14 days end, or the trainer can withdraw and get money back | §356(4)/(5) BGB | none |
| Order button reading "zahlungspflichtig bestellen" or equal | §312j(3) BGB | Stripe Checkout's "Abonnieren" (wording is Stripe's) |
| Total price incl. VAT, shown **before** checkout | PAngV | no price in the app at all (`licence_screen.dart:352-359`) |
| "Verträge hier kündigen" cancellation button, reachable without signing in | §312k BGB | only the Stripe portal behind "Abrechnung verwalten" (`licence_screen.dart:282-295`) |

That is a lot of legal text and UI for a product whose buyers are, by
definition, people running a training business.

**The recommendation: offer trainer plans to businesses only (B2B).** A
personal trainer selling coaching is an *Unternehmer* (§14 BGB). Saying so in
the terms, and asking at checkout ("I'm buying for my business"), removes the
withdrawal right, §312j and §312k entirely. It adds two small things:
collecting a VAT ID (Stripe Checkout's `tax_id_collection`) and handling
reverse charge for EU businesses outside Germany. The restriction has to be
real, though: a hidden checkbox no one reads doesn't make a consumer into a
business. The registration copy "Für Kunden" (`intl_de.arb:1560`) already
frames the account type as professional, which helps.

### 8c. VAT and invoices, either way

`TrainerLicenceService.cs:52-73` builds the Checkout session without
`automatic_tax`, `tax_id_collection` or `billing_address_collection`, and
`docs/trainer-licensing.md:264-266` already says turning on Stripe Tax is a
code change. Unless the operator is a §19 *Kleinunternehmer*, that change is
required before the first paid plan: German VAT on German buyers, the
customer's country's VAT for EU consumers (OSS), reverse charge for EU
businesses. Stripe produces §14 UStG-compliant invoices once the business
details are set in the dashboard.

Invoices and other vouchers must be kept for 8 years (§147(3) AO, §14b UStG, shortened from 10 by the BEG IV from 2025; the books and annual accounts stay at 10). That
retention **overrides** deletion (Art. 17(3)(b) GDPR): when a trainer deletes
their account, Stripe's copy of the invoices stays, and the privacy policy says
so.

### 8d. Deleting an account doesn't end the subscription

`AuthService.DeleteAccountAsync` (`AuthService.cs:135-187`) deletes the user
and cascades the `TrainerLicence`, but never calls Stripe. The subscription
keeps billing a person who has no account left. That is a consumer complaint
and a chargeback waiting to happen, and arguably processing without a
purpose. Fix: cancel the Stripe subscription (immediately or at period end,
per the terms) before deleting the licence row, and say so in the deletion
dialog. For RevenueCat, call its delete-subscriber API with the user id so
their copy goes too; the store subscription itself can only be cancelled by
the user in the store, which the dialog should say.

---

## 9. Data subject rights and retention

**Erasure (Art. 17).** Good: account deletion exists in the app, asks for the
password, removes photos from the bucket first and cascades the rest
(`AuthService.cs:135-187`, `UserRepository.cs:47-76`). Gaps: the warning
(`intl_en.arb:1408`) names workouts, meals and weight but not photos, chat,
measurements or check-ins; Stripe and RevenueCat aren't told (§8d); and Google
Play requires a **web page** where someone without the app installed can
request deletion. A section on the website with the email address is enough
for Play.

**Access and portability (Art. 15, 20).** `data_exporter.dart` exports CSVs
and a JSON dump, and its comment rightly says data ownership is never
paywalled. But it exports only **the device's** database. It leaves out what
lives only on the server: the account record, progress photos, chat messages
and attachments, check-ins, trainer relationships. Art. 15 covers all of it,
within one month. The minimum is a documented process (request by email,
answered by a script); the better answer is a `GET api/Auth/export` that zips
it.

**Rectification (Art. 16).** Exists: `UserSettingsScreen` edits name, email,
date of birth (`user_settings_screen.dart:228-296`).

**Storage limitation (Art. 5(1)(e)).** Some data is never purged:

| Data | Today | Suggested |
|---|---|---|
| Refresh tokens | revoked/expired rows kept forever | delete N days after expiry |
| Password reset tokens | only cleared when the same user asks again | delete after expiry |
| Device tokens | `LastSeenAt` recorded, never purged | delete when unseen for 90 days, or when FCM says invalid |
| Chat messages after a relationship ends | kept | decide a period, e.g. delete with the relationship after N months |
| Inactive accounts | kept forever | a stated period (e.g. 24 months) with an email warning first |
| Logs | emails in log lines (`GmailApiEmailService.cs:82`) | log the user id, not the address; Cloud Run's own retention (default 30 days) goes in the policy |

The number matters less than the fact that one is chosen, written in the
privacy policy, and enforced by a job (the `ChatAttachmentReaper` already is
one; the same hosted-service pattern fits).

---

## 10. Security (Art. 32)

The fundamentals are sound and worth stating: BCrypt passwords, short-lived
JWTs, hashed and rotating refresh tokens with reuse detection, rate-limited
auth endpoints, EU-region storage, end-to-end encrypted chat, 15-minute
presigned URLs, signature-checked webhooks. The gaps, smallest fix first:

1. **Password reset tokens are stored in plain text** (`AuthService.cs:201-208`,
   looked up raw at `:233`). A database read-only leak becomes account
   takeover for anyone with a pending reset. Store the SHA-256, as refresh
   tokens already are (`AuthService.cs:336`).
2. **Changing or resetting the password keeps every session alive**
   (`AuthService.cs:121-131,229-244`). The point of a reset is often "someone
   else is in my account". Revoke all refresh tokens on both.
3. **The reset link is built from the request's `Host`**
   (`AuthController.cs:129`) with `AllowedHosts: "*"` (`appsettings.json:8`).
   Cloud Run routes on the host, so a forged host doesn't reach the service
   today. But that is the platform protecting the code by accident. Read the
   public base URL from configuration instead.
4. **No HSTS and no security headers** on the API or the web bundle's nginx
   (`fittnes_tracker/nginx.conf`). Add HSTS, `X-Content-Type-Options`,
   `Referrer-Policy`, and `frame-ancestors 'none'` for the console (clickjacking
   on a console that can delete clients).
5. **Android backup is on by default** (`AndroidManifest.xml` sets no
   `allowBackup`). The unencrypted health database (`fittracker.sqlite`) ends
   up in the user's Google Drive backup. Either exclude the database with
   `dataExtractionRules` or set `allowBackup="false"`; the server already holds
   the data.
6. **Rate limiting keys on the remote IP** without `ForwardedHeaders`
   (`Program.cs:110-161`). Behind Cloud Run's proxy that may be one bucket for
   everyone, which is a lockout, not a limit. Verify in the logs, then add
   `UseForwardedHeaders`.
7. **Progress photos are not end-to-end encrypted**; the doc says so
   (`docs/trainer-progress-photos.md:156`). That's a fair trade-off, and the
   privacy policy should state it.

A data breach involving health data must be reported to the authority within
72 hours (Art. 33) and usually to the users (Art. 34). Writing down now who
does that and how (a half-page runbook) is cheaper than inventing it during one.

---

## 11. Age

Germany did not lower the Art. 8 GDPR age, so it is **16**: below that, consent
for an online service needs a parent. Since the whole app rests on consent
(§7), 16 is the floor.

Today the app checks **13**, only on the client (`register_screen.dart:97-103`,
`intl_en.arb:983`). The API accepts any date of birth (`AuthService.cs:59-102`).
The check also counts 365 days a year, so it is off by the leap days. Fix:
raise it to 16, compare calendar dates, and enforce it in `RegisterAsync`. Then
set the store listings' target audience to match (Play's Families policy is
triggered by including under-13s; Apple's age rating questionnaire as well).

---

## 12. Accessibility (BFSG, the European Accessibility Act)

Since 28 June 2025 the *Barrierefreiheitsstärkungsgesetz* requires e-commerce
services offered to consumers to be accessible, with an accessibility statement.
**Micro-enterprises providing services are exempt** (§3(3) BFSG: fewer than 10
employees and at most €2 million annual turnover or balance sheet). A solo
developer is almost certainly exempt, and the trainer plans, if made B2B-only
(§8b), are outside the law anyway.

The codebase already does more than most: WCAG AA contrast tests in both
themes (`test/core/contrast_test.dart`), semantics labels across the console,
a reduced-motion switch (`forge_motion.dart`), and a browser audit of unnamed
controls (`e2e/tools/audit.ts`). Three cheap fixes regardless of the
exemption, all in `web/index.html`:

- `maximum-scale=1.0, user-scalable=no` blocks pinch-zoom: a WCAG 1.4.4 failure.
- `<html>` has no `lang`, so screen readers guess the language.
- The title is `fittnes_tracker` and the description "A new Flutter project."
  (also in `manifest.json`).

The paywall's plan cards (`paywall_screen.dart:407-468`) have no selected/radio
semantics and the Settings links (`settings_screen.dart:1233-1274`) are bare
`GestureDetector`s with no button role. These fall under CLAUDE.md's own
accessibility rules even where no statute applies.

---

## 13. Wellness, not medicine

An app that diagnoses, treats or monitors a disease is a medical device (EU
MDR), with certification costs no indie app can carry. ForgeForm stays out by
**what it claims**: general fitness and nutrition, no disease, no therapy. The
store notes (`PLAY_NOTES.md`) and strings make no medical claims today. Keep it
that way, and add a sentence the app currently lacks: *"ForgeForm is not
medical advice. Talk to a doctor before large changes to diet or training,
especially if you are pregnant, have a medical condition or a history of
eating disorders."*

One code point makes that sentence matter. The Mifflin-St Jeor target never
goes below 1200 kcal (`user_goals_provider.dart:224-269`), but the adaptive
estimate subtracts 400 kcal with **no lower limit**
(`adaptive_tdee_service.dart:24-107`) and shows the result as
"Empfohlenes Tagesziel". On a small, light user that can recommend an intake
no dietitian would. The fix is to apply the same floor. It's not strictly a
legal rule, but it is the line a product-liability claim would start from.

---

## 14. What does not apply, and why

Listed so nobody spends a week on them.

| Rule | Why not |
|---|---|
| EU AI Act | no AI features; the barcode scanner (ML Kit) is a library inside the app, not an AI system ForgeForm places on the market |
| EU Data Act | applies to connected products and their data; the app reads no device sensors |
| NIS2 | size thresholds (50+ staff or €10m) |
| ODR platform link (Art. 14 ODR Regulation) | the platform was shut down on 20 July 2025 and the duty repealed; **remove** any such link rather than add one |
| §36 VSBG dispute-resolution notice | only for traders with more than 10 employees |
| Cookie consent | see §4 |
| Marketing email consent (§7 UWG) | the only email sent is the password reset; no newsletter exists. Becomes relevant the day one is added: double opt-in |

Two that apply lightly. The **Digital Services Act** treats storing users'
content (photos, chat attachments) as hosting; even a micro-enterprise must name
a single point of contact (Art. 11–12) and describe content rules in its terms
(Art. 14). An email address in the Impressum and one paragraph in the terms
cover both. **Secrecy of telecommunications** (§3 TDDDG) applies to the chat as
an interpersonal communication service. The end-to-end encryption already does
the heavy lifting; the rule means the operator never reads or analyses messages,
which is already how it's built.

---

## 15. Order of work

Grouped so each step is independently shippable:

1. **Texts** (no code, needs §3's answers): Impressum, German + English privacy
   policy, trainer terms (B2B), a short user terms page, a deletion-request page.
   Host them on the website.
2. **Links**: legal links on the Welcome, login and registration screens,
   Settings, the paywall and the console shell. All localised.
3. **Web third parties**: self-hosted fallback fonts, RevenueCat out of the web
   build, and the e2e test that fails on any foreign host.
4. **Consent**: the health checkbox at registration (stored, API-enforced,
   asked once of existing users), the full trainer disclosure with a checkbox,
   and a "Leave trainer" action.
5. **Age 16**, enforced on the server.
6. **Deletion**: cancel Stripe, tell RevenueCat, complete the warning text.
7. **Stripe**: B2B confirmation, tax and VAT ID collection, prices visible
   before checkout.
8. **Security**: hashed reset tokens, session revocation, base URL from
   config, headers, Android backup rules.
9. **Retention jobs** and the server-side export.
10. **Wellness disclaimer** and the calorie floor; `web/index.html` fixes.

---

## 16. The lesson

Everything in this document was invisible to the type checker and the test
suite, for one reason: the requirement was never written anywhere the code
could see. The fixes that last are the ones that turn a legal rule back into
something a build can fail on. The e2e test that rejects foreign hosts, an API
that refuses a registration without consent, a server-side age check, a retention job with
a test. A rule enforced only by a screen, a checklist or a memory decays the
same way the sync bugs in the other documents did, one well-meant change at a
time.

---

## 17. What was fixed, and why it was harder than the plan said

The four rows marked fixed in §2 were done together: the web third-party requests
(§4), health-data consent (§7a), trainer sharing and leaving (§7b), and the first
five security items (§10). Everything else in this document is still open, and the
Impressum, the privacy policy, the trainer terms and the Stripe work are text and
decisions that no code change can supply. The gap list is unchanged where it was
not touched.

### 17.1 Third parties on the web: the plan in §4 would not have worked

§4 proposed keeping RevenueCat out of the web build with a conditional import,
"the pattern already used for `app_database_connection_web.dart`". A conditional
import chooses between *Dart files*. It cannot stop a *plugin* from loading,
because Flutter generates the web plugin registrant from the dependency graph, not
from what `lib/` imports: `purchases_flutter` is in `pubspec.yaml`, so its web
implementation registers itself at startup, and its `registerWith` injects a
dynamic `import()` of a script from `cdn.jsdelivr.net` before any application code
runs. The check that would have caught the mistake is the one the fix adds: a
browser, a request log and an allow-list.

What stops it is a Content-Security-Policy in `web/index.html`:
`script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval' blob:`. The request is
refused by the browser itself (Playwright reports it as a failed request with the
text `csp`), so the visitor's address is never sent. It is a `<meta>` tag rather
than a header on purpose: the host for the bundle has not been chosen
(`CLAUDE.md`, "Web support"), and a policy that ships inside the bundle follows it
to any host. It does not restrict `connect-src`, because the API address is a
build define.

Blocking the script has a consequence the plan did not mention. The plugin's
`import()` can no longer succeed, and its initialisation promise is then never
completed, so *every later call into the plugin waits forever*. `AccessProvider.reset()`
called `Purchases.logOut()` unguarded, which meant sign-out and account deletion on
the web would have hung the moment the script was blocked. (They probably already
hung in any sandbox with no route to the CDN, which is the kind of thing the e2e
suite never asked.) Both `reset()` and `restorePurchases()` now return early on web,
like `_checkRevenueCat` and `getCurrentOffering` already did. The general lesson is
that *blocking a dependency is a change to every caller of it*, not only to the
place that loads it.

Fonts were fixed the way §4 described, with one correction found by measuring.
`web/flutter_bootstrap.js` sets `fontFallbackBaseUrl` to `fallback-fonts/`, and
the folder mirrors Google's layout (`roboto/v32/<file>.woff2`) because the engine
appends that path. On Flutter 3.47.7 the engine does **not** fetch Roboto at boot
(a control run with the default Google URL showed no request), so the boot-time
font leak that §4 and the old e2e comment described was not reproducible; the
reproducible leak was jsDelivr. What the setting does catch is the *next* glyph the
bundled Montserrat and Exo 2 lack: typing an emoji or a CJK character makes the
engine request Noto fonts. Those requests now go to our own origin. **They
404, so such a glyph draws as a box on the web instead of being fetched from
Google.** That is the price of not telling Google who is using the console, and it
is visible in chat and in client names. If it matters, the way back is to copy the
exact files the engine asks for (they are named in the browser's network log) into
`web/fallback-fonts/`, which is a bundle-size decision and not a legal one.

`e2e/tests/app-boot.spec.ts` now has `contacts no host but its own origin and its
API while booting`, which records every request origin and fails on anything else
(a request the page's own CSP refused does not count: it never left). The old
tolerance for `fonts.gstatic.com` is gone from `boots without throwing`. This is
the part that makes the rule last: the next plugin that phones home fails a build.
A new legitimate backend belongs in `API_ORIGINS` in that file, on purpose and in
review.

### 17.2 Health-data consent

`User.HealthConsentAt` and `HealthConsentVersion` record when and which wording.
`POST api/auth/register` answers `400 {error: "health_consent_required"}` without
the current version, and `AuthService.RegisterAsync` refuses it too, so a caller
that skips the controller gets nothing either. The client sends the version, and
the register screen's checkbox is never pre-ticked and refuses to submit unticked
(`ConsentCheckbox`, one widget for every consent).

The part worth understanding is how *existing* accounts are asked. The obvious
place is the login response, and it is wrong: the app restores a cached session on
a cold start without signing in again, so most existing users would never see the
login response again. `GET api/TrainerClient/status` is the one answer the app
fetches on every start, so `healthConsentRequired` travels there, and
`HealthConsentGate` (wrapped around `ProfileSetupGate` in `PostAuthHome`) shows the
question when the server says to. It is deliberately not cached on the device: a
start without a network skips the question rather than asking from stale state, and
the next start that reaches the server asks. It shows the app until the server says
otherwise, so an account that has already consented never meets a spinner or a
swapped subtree (`docs/mobile-data-usage.md` §10); an account that has not will see
the app for as long as the status call takes before the question replaces it, which
is accepted for a one-off question about data they already have.

Withdrawing (Art. 7(3)) is a Settings entry that explains the app cannot work
without the consent and hands over to the existing delete-account flow. There is no
"withdraw but keep the account" state, so none was built.

The version strings (`"1"`) live in `ConsentVersions.cs` and
`consent_versions.dart`. Change the wording, change both. Only the current version
is accepted; when a text changes, accept the old one too until the builds that show
it are gone, or those builds can no longer register.

### 17.3 Sharing with a trainer, and leaving

Redeeming an invite now sends a body, `{version}`, and the API checks it
*first*, before the code is even looked up (`AcceptInviteStatus.ConsentRequired`,
`400 sharing_consent_required`), then stores it on `TrainerClient.SharingConsentVersion`
beside the existing `AcceptedAt`. The join screen lists what a trainer actually reads
(workouts and notes, weight and measurements, progress photos including those from
before joining, nutrition, check-ins, chat, and that they can set targets, plans and
meals) above an unticked box, and the button refuses without it. The screen now
scrolls: the longer text made the old fixed `Column` overflow, which a test caught.

"Leave trainer" needed one thing the app did not have: the client's own
relationship id, which `TrainerClientStatusDto` now carries (`RelationshipId`).
`DELETE api/TrainerClient/{id}` already let either party end a relationship, and
every trainer read already requires `Active`, so the new tile in Settings (with the
confirmation CLAUDE.md asks of destructive actions) stops the sharing with no new
server rule.

### 17.4 Security

| Item | What changed | What the tests/compiler could not tell you |
|---|---|---|
| Reset tokens | Stored as SHA-256, looked up by hash; same column, no migration | Raw tokens from before the change simply stop matching; they expire in 15 minutes |
| Sessions | `RevokeRefreshTokensAsync` on reset and on change-password; change-password now **returns a fresh token pair** | The client must store it (`AuthNotifier.changePassword` does) or the device that changed the password is signed out at its next refresh. Presenting a revoked refresh token trips reuse detection, which revokes the whole chain, so a test must refresh the live token *before* the dead one |
| Reset link | Built from `App:PublicBaseUrl`, falling back to the request host with a warning | The link points at the *API* (it redirects to the `forgeform://` deep link), not at the web app, so `Cors:AllowedOrigins` was the wrong thing to reuse. The key `App:PasswordResetUrl` was read by nothing and is gone |
| Headers | `UseSecurityHeaders()` writes HSTS, `nosniff`, `Referrer-Policy` and `frame-ancestors 'none'` on every API answer; `nginx.conf` does the same for the bundle | `UseHsts()` would have sent **nothing**: it only acts on requests it sees as HTTPS, and behind Cloud Run the container listens on plain HTTP with no forwarded-headers middleware. In nginx, any `add_header` inside a `location` discards the server-level ones, so the cache rules moved into a `map` and the file has no `add_header` in a location |
| Android backup | `android:allowBackup="false"` | The database is unencrypted health data and the server already holds it |

`nginx.conf` is not what serves production: no workflow deploys that image, and the
docs name Netlify. Whatever host is chosen must send the same four headers, as it
must rewrite unknown paths to `/index.html`; there is no `_headers` file yet.
Items 6 and 7 of §10 (forwarded headers for the rate limiter, the progress-photo
note in the policy) are untouched.

### 17.5 What this does not do

Nothing here is a lawyer's work. The consent wording is the engineer's wording from
§7a and §7b, in English and German, and should be checked. The privacy policy still
does not mention any of it; until it does, a consent checkbox points at a document
that does not describe the processing, which is the next thing to write. Builds
shipped before this change cannot register or join a trainer (they send no consent),
because the API now refuses; that is what "API-enforced" costs.

### 17.6 The lesson

The plan in §4 was written from a read of the code and was wrong in a way no
read would show: whether a conditional import excludes a plugin is a fact about the
Flutter tool, found only by building the bundle and watching the network. Two of
this section's findings (the font request that does not happen, the sign-out that
would have hung) came from running the thing rather than reasoning about it. A
legal fix is still a code change, and a code change is checked by running it.

---

## 18. Re-check, two days later

The review was run again against `main` after §17's commit (b1d91f8) and the
releases that followed it. Two questions: are §17's fixes right, and what is
still open. The legal statements in §§4–14 were also checked against current
sources this time, which the first pass had not done. Two were corrected in
place: §8a over-stated how much of an in-app sale the store takes on (Google's
agreement makes it the developer's agent; the contract of sale is ForgeForm's),
and §8c's retention period for invoices is now 8 years, not 8–10. Everything
else held: the ODR platform did close on 20 July 2025 and its link duty with it;
the BFSG exempts micro-enterprises that provide services (fewer than 10 people,
at most €2 million turnover or balance sheet); Germany kept 16 as the Art. 8 age;
and `fontFallbackBaseUrl` is a documented engine option.

§17's code holds up. Registration and redemption are refused by the service, not
only the controller; the gate asks once and offers only "agree" or "sign out";
reset tokens are looked up by hash everywhere they are read; password change and
reset revoke every refresh token; the CSP and the origin allow-list are in place.
Three things are new.

### 18.1 Consent was added for new relationships only

`SharingConsentVersion` is set in exactly one place, when an invite is redeemed
(`TrainerClientRepository.cs:132`). The migration that adds it
(`20261014160845_AddConsentRecords.cs`) leaves it null on every existing row,
and no read checks it: the console's endpoints still ask only for an `Active`
relationship. So every client who joined a trainer before b1d91f8 is still being
read (photos, measurements, check-ins) under the old three-category sentence,
with nothing recorded. The same holds in a weaker form for health consent:
`HealthConsentAt` is asked of an old account by the app's gate, but the trainer
reads that account's data whether or not the client has opened the app since.

This is the classic shape of a consent fix: the new path is guarded and the
data already in the system is not. Nothing failed, because no test makes a
relationship *before* the code that guards relationships existed. The fix
mirrors §17.2:

- `TrainerClientStatusDto` gets `sharingConsentRequired`, true for an Active
  relationship with a null `SharingConsentVersion`, and the app asks once with
  the join screen's text and checkbox (agree, or leave the trainer).
- The console's reads treat a relationship without a sharing consent, or a
  client without a health consent, as not readable yet ("Waiting for your
  client to confirm sharing"), the same way they already treat `locked` for
  premium. That is the part that makes it API-enforced; the question alone
  is a UX guard.

### 18.2 The consent points at nothing

All three consent screens (registration, `HealthConsentGate`, the join screen)
show a checkbox and a sentence, and none links the privacy policy. Consent under
Art. 4(11) GDPR must be *informed*, which for Art. 9 data means the person can
see who processes it, why, where it goes and for how long, before ticking. Today
that information doesn't exist anywhere (§6), so the consent rests on one
sentence. The order of work in §15 put the texts first for this reason. When
the policy exists, each of the three screens gets a "Privacy policy" link beside
the box, and the policy's version goes with the consent version: change one,
change both.

### 18.3 The web still talks to Open Food Facts

The boot-time allow-list (§17.1) is right, and it is also only about boot. On
the web, searching for a food or scanning a barcode sends the term and the
visitor's IP from the browser to `world.openfoodfacts.org` /
`search.openfoodfacts.org` (`nutrition_repository.dart`), which no test sees.
That is a request the user started, for a feature they asked for, so it needs
no consent, but it does need a line in the privacy policy (French non-profit,
no processor contract; the request carries the search term). The alternative,
if the policy line is unwelcome, is to proxy the search through the API, which
also hides the visitor's IP. The User-Agent on the mobile requests still carries
the developer's personal email (§2, P2).

### 18.4 Still open, unchanged since §2

Checked in code on `main`:

| Item | Where it stands |
|---|---|
| Impressum | none (§5) |
| Privacy policy | unchanged since before the review; still English only, still names no processor, still mentions Google Fit |
| Minimum age | 13, client side only (`register_screen.dart:110`); the API accepts any date of birth |
| Deletion and Stripe | `DeleteAccountAsync` still never calls Stripe or RevenueCat |
| Paywall copy | "Upgraden", "Premium {duration} kostenlos testen", no billing period, no links |
| Stripe checkout | no tax, tax-ID or billing-address collection; no price before checkout |
| Retention | no purge of refresh, reset or device tokens |
| Export | local database only |
| Email | Gmail API on a personal account |
| Calorie floor | `adaptive_tdee_service.dart` has no lower limit; no disclaimer anywhere |
| FCM | `senderName` in plain text |
| Rate limiter | no `ForwardedHeaders` |
| `web/index.html` | `user-scalable=no`, no `lang`, title `fittnes_tracker`, description "A new Flutter project." |

The order in §15 still stands, with §18.1 moved up beside step 4: it is the
only open item where data is being shown to someone today without the consent
the rest of the app now asks for.

