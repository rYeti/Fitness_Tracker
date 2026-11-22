# Premium & paywall — spec

Prefix `PREM` · Status: as-built 2026-11-22 · Code: API `Controllers/RevenueCatEntitlementController.cs`, `RevenueCatWebhookController.cs`, `Services/RevenueCatService.cs`, `RevenueCatSnapshot.cs`, `SubscriptionCanceller.cs`; app `lib/core/providers/access_provider.dart`, `lib/feature/premium/` (`paywall_screen.dart`, `paywall_launcher.dart`, `premium_gate.dart`, `plan_limit.dart`)

## 1. Purpose
ForgeForm Pro for trainees: what it unlocks, how a user buys it (Play in the Android app,
RevenueCat Billing with Stripe on the web), and how every surface knows whether a user has
it.

## 2. Scope
In: entitlement sources, `AccessProvider.hasPremiumAccess`, `PremiumGate`, the paywall and
its feature list, free-tier limits, web checkout, cancellation on account deletion.
Out: trainer plans (`LIC`) — they grant Pro, but that is the licence's rule.

## 3. Domain model
- Entitlement `ForgeForm Pro` (RevenueCat), any store.
- `RevenueCatSubscription` `(UserId, ExpiresAt, LastEventAt)` written from the webhook.
- `AccessProvider`: `_isPremium` (store), `_proFromLicence` (server-computed), `proFromStore`,
  `isTrainer`, `isTrainerClient`, `proEndsAt`.

## 4. Requirements

**Who has Pro**
- PREM-R1 `hasPremiumAccess` SHALL be `_isPremium || _proFromLicence`, and SHALL NOT include
  `isTrainerClient` (a relationship is free to mint). Three regression tests pin this.
- PREM-R2 WHERE the app runs in a browser, Pro SHALL be known only from the server
  (`proFromStore`, recorded from RevenueCat's webhook for any store carrying the
  entitlement).
- PREM-R3 WHERE `kIsWeb`, no code SHALL call `Purchases.*` (its calls never complete once the
  CSP blocks the script).
- PREM-R4 A server-side premium check for a *client's* data SHALL use the client's
  entitlement (`DerivesProAsync(clientId)` or `IRevenueCatService.IsEntitledAsync(clientId)`).

**Gates**
- PREM-R5 Every new premium-gated feature SHALL be added to `PaywallScreen._features()` with
  a `paywallFeature*` string in both `intl_en.arb` and `intl_de.arb`, in the same change.
- PREM-R6 A gate SHALL block creating new premium data only; viewing, editing, deleting and
  exporting what already exists SHALL stay free.
- PREM-R7 A write endpoint for synced data SHALL never be refused for premium (a refused dirty
  row blocks the pull); the gate lives in the app (`PremiumGate`) or on the read.
- PREM-R8 Free limits (today): 1 self-made workout plan (`mayCreatePlan`, counting from the
  database, trainer-assigned plans excluded); 3 meal templates
  (`MealTemplateRepository.freeTemplateLimit`); plan durations 4/8/12 weeks (26/52 weeks
  Pro); Free choice schedule Pro; rest timer Pro; micronutrient detail Pro; body
  measurement entry Pro; progress history ranges, PBs, exercise graphs, weight–calorie
  correlation and adaptive TDEE Pro.
- PREM-R9 Every plan-creating entry (button, import) SHALL ask `mayCreatePlan` before it
  opens anything.

**Selling**
- PREM-R10 The paywall SHALL advertise exactly the option the purchase buys, including a free
  trial only when the store offers it to this user; a Play trial arrives in days.
- PREM-R11 Every price SHALL carry its period, and the buttons SHALL say they lead to the
  store's order sheet.
- PREM-R12 Account deletion SHALL cancel every renewing `rc_billing` subscription through
  RevenueCat API v2 *before* forgetting the customer; on any failure, or when the web sells
  without `V2SecretApiKey`/`ProjectId`, it SHALL throw `SubscriptionNotCancelledException`
  (503, account kept). A 404 reads as "no customer" only with the `resource_missing` body.
- PREM-R13 The web purchase link SHALL be built on the server (`GET
  api/revenuecat/web-purchase-link`) with the caller's account id; 404 SHALL mean the web
  sells nothing (`RevenueCat:WebPurchaseLink` unset).
- PREM-R14 `POST api/revenuecat/refresh` SHALL be rate-limited (`store-refresh`, 10/min).
- PREM-R15 The production web link SHALL NOT be configured until the duties in
  `docs/web-pro-billing.md` §6 are done.

## 5. Invariants
- PREM-I1 A relationship-based grant made Pro free to anyone with a spare email
  (`docs/trainer-licensing.md`).
- PREM-I2 A feature invisible to free users and missing from the paywall has no path back to
  itself (CLAUDE.md).
- PREM-I3 Sign-out once hung on a web `Purchases` call (`docs/legal-compliance-eu-de.md` §17).

## 6. Interfaces
`GET api/revenuecat/web-purchase-link`, `POST api/revenuecat/refresh`,
`POST api/revenuecat/webhook`; `openPaywall`, `showWebCheckout`, `PremiumGate`,
`mayCreatePlan`, `AccessProvider`.

## 7. Non-functional
- An iPhone in a browser can't buy Pro (`docs/iphone-web-app.md`).

## 8. Acceptance criteria
- Given an Active trainer relationship and no paid licence or purchase, `hasPremiumAccess` is
  false (PREM-R1).
- Given a free user with one own plan, any plan-create entry opens the paywall (PREM-R9).
- Given Stripe can't cancel on deletion, the account still exists and the API answers 503
  (PREM-R12).

## 9. Open questions
- Q-PREM-1 The paywall lists "Unlimited custom foods (free: up to 10)", but no limit on
  custom foods is enforced in the app. Enforce 10, or drop the line?
- Q-PREM-2 The paywall lists "Export workout data (CSV)" as Pro, but Settings' export is
  "free for everyone" (workouts, weight, measurements, nutrition, full JSON). Which is meant?
- Q-PREM-3 The rest timer is behind `PremiumGate` in Settings but isn't on the paywall's
  feature list. Add it (PREM-R5), or ungate it?
- Q-PREM-4 Is RevenueCat web billing live in production, or still waiting on §6's legal
  duties?

## 10. Sources
`docs/web-pro-billing.md`, `docs/paywall-free-trial.md`, `docs/trainer-licensing.md`,
`docs/revenuecat-self-managed-pins.md`, `docs/gym-tab-and-plan-limit-fixes.md`,
`docs/legal-compliance-eu-de.md` §18–§19.
