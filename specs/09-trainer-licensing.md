# Trainer licensing — spec

Prefix `LIC` · Status: as-built 2026-11-22 · Code: API `Models/TrainerLicence.cs`, `Services/LicencePlanCatalog.cs`, `TrainerLicenceService.cs`, `Controllers/TrainerLicenceController.cs`, `StripeWebhookController.cs`, `Filters/RequireEntitledLicenceFilter.cs`; app `feature/trainer_console/{data/trainer_licence_*,domain/models/trainer_licence.dart,presentation/providers/trainer_licence_provider.dart,presentation/view/licence_screen.dart,presentation/widgets/{licence_banner,seat_meter}.dart}`

## 1. Purpose
What makes someone a trainer, how many clients they may coach, what they pay (Stripe), and
what happens when they stop paying. A paid, current licence also gives Pro to the trainer
and every Active client.

## 2. Scope
In: tiers, seats, checkout and portal, Stripe webhook, grace and read-only, the write filter,
the licence screen.
Out: invite mechanics (`REL`), Pro for trainees (`PREM`).

## 3. Domain model
- `TrainerLicence` `(TrainerId, Tier: Free|Solo|Pro|Studio, SeatLimit, Status:
  Active|Trialing|PastDue|Canceled, HasUsedTrial, StripeCustomerId, StripeSubscriptionId,
  CurrentPeriodEnd, GraceEndsAt, LastStripeEventAt)`.
- Seats (`LicencePlanCatalog`, the only place): Free 3, Solo 10, Pro 30, Studio 100.
- Prices: in Stripe, keyed by `Stripe:Prices:{Tier}`.
- `IsEntitled` = Active or Trialing, or still inside `GraceEndsAt`.
  `GrantsPro` = non-Free tier and `IsEntitled`.
- **Seat** = an Active relationship or an unexpired Pending invite.

## 4. Requirements
- LIC-R1 A licence SHALL be created only at registration with `accountType` trainer
  (`CreateFreeAsync` from `AuthService.RegisterAsync`); existing accounts can't convert and the
  trainee app SHALL offer no route to one. The repository SHALL have no `GetOrCreateAsync`.
- LIC-R2 `IsTrainer` SHALL be `licence != null`, not "has clients".
- LIC-R3 Every licence endpoint SHALL be a pure read or a Stripe redirect, and SHALL refuse a
  non-trainer with `not_a_trainer`.
- LIC-R4 Pro SHALL derive from `GrantsPro` and nothing else.
- LIC-R5 The seat limit SHALL be enforced at invite mint and again at redemption (`REL-R4`).
- LIC-R6 Over the limit SHALL block new invites and SHALL never revoke a client; the UI SHALL
  say "Nobody is removed, but you can't add more".
- LIC-R7 WHEN Stripe reports a subscription unhealthy, a 14-day grace window SHALL open —
  started, never extended by later failures.
- LIC-R8 WHILE in grace, the console SHALL show a banner and clients SHALL be warned
  (`proEndsAt`) and offered their own Pro.
- LIC-R9 WHILE past grace, the console SHALL be read-only: every mutating console endpoint
  SHALL carry `RequireEntitledLicenceFilter`, applied per action. Nothing SHALL be deleted.
- LIC-R10 `DELETE api/TrainerConsole/{clientId}/nutrition-targets` SHALL be the one console
  write without the filter, so a lapsed trainer can still release a client (`TNUT-R6`).
- LIC-R11 Checkout SHALL always collect a payment method; the 14-day trial SHALL be one per
  customer (`HasUsedTrial`).
- LIC-R12 The Stripe portal SHALL allow cancel, payment-method updates and paid↔paid switches
  only — Free is never a downgrade target (portal configuration, not code).
- LIC-R13 Prices SHALL be read from Stripe (`GET api/TrainerLicence/prices`), cached one hour,
  a failure not cached, and never shown without their period.
- LIC-R14 Stripe events SHALL be applied in order by `LastStripeEventAt`; the webhook's API
  version SHALL match the SDK.
- LIC-R15 `WEB_ORIGIN` SHALL be the console's address, because Stripe returns to the first
  allowed origin.
- LIC-R16 Trainer plans SHALL be sold to businesses only (`LEGAL-R14`).

## 5. Invariants
- LIC-I1 `GET api/TrainerLicence/me` used to provision a licence, turning anyone who opened
  the plan screen into a permanent trainer (`TrainerProvisioningTests`).
- LIC-I2 Checking seats only at mint made the limit advisory (`docs/trainer-licensing.md`).
- LIC-I3 Premium quotas are still enforced client-side only; server-side quota enforcement is
  out of scope by decision.

## 6. Interfaces
`GET api/TrainerLicence/me`, `GET api/TrainerLicence/prices`,
`POST api/TrainerLicence/checkout-session`, `POST api/TrainerLicence/portal-session`,
`POST api/stripe/webhook`; `LicenceScreen`, `LicenceBanner`, `SeatMeter`,
`TrainerLicenceProvider`.

## 7. Non-functional
- Stripe test and live modes are separate; the dashboard checklist is in
  `docs/trainer-licensing.md` "Going live".

## 8. Acceptance criteria
- Given a trainee account, `GET api/TrainerLicence/me` answers `not_a_trainer` and creates
  nothing (LIC-R1, LIC-R3).
- Given a Free licence with 3 seats used, a 4th invite is refused (LIC-R5).
- Given a licence 15 days past a failed payment, every filtered console write is refused and
  every client is still on the roster (LIC-R9).

## 9. Open questions
- Q-LIC-1 Studio seats: code gives 100, `PRODUCT.md` says the owner said 200. Which is right?
- Q-LIC-2 Currency and billing period for trainer plans are "not yet stated by the owner"
  (`PRODUCT.md`). Euros, monthly?
- Q-LIC-3 Should premium quotas ever be enforced server-side (LIC-I3), or is client-side
  enforcement the permanent decision?

## 10. Sources
`docs/trainer-licensing.md`, `docs/plan-copy-roster-and-prices.md`,
`docs/web-hosting-dokploy.md`, `PRODUCT.md`.
