# Legal & privacy — spec

Prefix `LEGAL` · Status: as-built 2026-11-22 · Code: `Models/ConsentVersions.cs`, `Models/MinimumAge.cs`, `Controllers/CancellationController.cs`, `Services/RetentionSweeper.cs`, `Services/SubscriptionCanceller.cs`; app `feature/auth/data/consent_versions.dart`, `minimum_age.dart`, `core/widgets/legal_links.dart`, `consent_checkbox.dart`, `core/data_export/`; `website/` legal pages

## 1. Purpose
Keep ForgeForm lawful under EU and German law (GDPR, TDDDG, DDG, BGB, PAngV, BFSG): health
data needs explicit, recorded, API-enforced consent; nothing contacts a third party before
consent; a consumer can cancel; data can be exported and is deleted on request.

## 2. Scope
In: consent versions, minimum age, trainer data-sharing consent, the §312k cancellation
button and form, legal links, the no-third-party rule for web, data export, retention.
Out: the paywall's price wording (`PREM`), account deletion mechanics (`AUTH-R22`).

## 3. Domain model
- `ConsentVersions.Health = "1"`, `ConsentVersions.TrainerSharing = "1"` (API), mirrored in
  `consent_versions.dart`.
- `User.HealthConsentAt`, `User.HealthConsentVersion`; `TrainerClient.SharingConsentVersion`.
- `MinimumAge.Years = 16` (calendar years), mirrored in `minimum_age.dart`.

## 4. Requirements

**Consent**
- LEGAL-R1 The API SHALL refuse registration and a trainer join without the current
  consent version.
- LEGAL-R2 A change to a consent wording SHALL change the version on both sides in the same
  change.
- LEGAL-R3 WHEN the status answer carries `healthConsentRequired`, the app SHALL ask once
  through `HealthConsentGate` (never from the login response, which a restored session
  skips) and record it via `POST api/auth/health-consent`.
- LEGAL-R4 The API SHALL refuse a date of birth under 16 calendar years, at registration and
  on change.
- LEGAL-R5 The trainer invite link SHALL fill the code, never tick the sharing consent
  (`REL-R8`).

**Third parties**
- LEGAL-R6 The web bundle SHALL NOT contact any host other than its own origin and the API
  before consent. `e2e/tests/app-boot.spec.ts` SHALL fail on any such request.
- LEGAL-R7 The console's CSP SHALL refuse third-party scripts; fonts and the barcode reader
  SHALL be self-hosted.

**Cancellation (§312k BGB)**
- LEGAL-R8 The "Verträge hier kündigen" footer button SHALL lead to `/de/kuendigen`
  (`/cancel` in English), a script-free form whose `form-action` names only the API.
- LEGAL-R9 `POST api/cancellation` SHALL email the declaration to the operator *before* it
  confirms anything to the consumer, and SHALL cancel nothing itself.
- LEGAL-R10 Abuse SHALL be limited by `CancellationConfirmationLimiter`, the honeypot and the
  `cancellation` rate policy; a declaration is always recorded first.
- LEGAL-R11 The withdrawal notice and model form SHALL be the statutory texts, word for word.

**Links and pages**
- LEGAL-R12 Legal URLs SHALL live in `LegalLinks`; `LegalLinksRow` SHALL be the only widget
  that shows them, and it SHALL take the app's locale (German pages for German).
- LEGAL-R13 The website SHALL link the Impressum and privacy policy from every page.
- LEGAL-R14 Trainer plans SHALL be sold to businesses only.

**Data**
- LEGAL-R15 The app SHALL let every user, free or Pro, export their data (`DataExporter`:
  workouts, weight, measurements and nutrition as CSV, everything on the device as JSON).
- LEGAL-R16 A deleted account SHALL also end its paid subscriptions (`PREM-R12`).
- LEGAL-R17 Invoices SHALL be kept 8 years.
- LEGAL-R18 No access log SHALL be written by either nginx (`OPS-R6`).

## 5. Invariants
- LEGAL-I1 A legal rule lasts only once a build can fail on it
  (`docs/legal-compliance-eu-de.md`).
- LEGAL-I2 On Google Play ForgeForm, not Google, is the seller (§18).
- LEGAL-I3 A legal fact in the docs carries its source.

## 6. Interfaces
`POST api/auth/health-consent`, `POST api/cancellation`, `website/` `/de/kuendigen`,
`/cancel`, Impressum and privacy pages, `LegalLinksRow`, `ConsentCheckbox`,
`HealthConsentGate`, data export in Settings.

## 7. Non-functional
- No cookie banner is needed while LEGAL-R6 holds; adding any third-party request changes
  that.

## 8. Acceptance criteria
- Given a register request without `ConsentVersions.Health`, the API refuses (LEGAL-R1).
- Given the built web bundle booting, no request leaves for a third host (LEGAL-R6).
- Given the email to the operator fails, the cancellation page does not confirm (LEGAL-R9).

## 9. Open questions
- Q-LEGAL-1 Operator name and address for the Impressum are not provided (`PRODUCT.md`).
  Who is the legal operator?
- Q-LEGAL-2 Export today is free for everyone: CSVs of workouts, weight, measurements and
  nutrition, plus a full JSON (`DataExporter`). It covers device data only — chat, check-ins,
  photos and avatar (online-only) aren't in it. Is that enough for GDPR Art. 15/20, or should
  the API offer a full server-side export?
- Q-LEGAL-3 Which items in `docs/legal-compliance-eu-de.md`'s "what's missing" list are
  still open? The spec lists only what's done.

## 10. Sources
`docs/legal-compliance-eu-de.md` (§17–§20), `docs/security-medium-findings.md`,
`docs/web-pro-billing.md` §6, `docs/iphone-web-app.md`.
