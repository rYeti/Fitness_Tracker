# Auth & accounts — spec

Prefix `AUTH` · Status: as-built 2026-11-22 · Code: `Controllers/AuthController.cs`, `Services/AuthService.cs`, `Services/SessionVersions.cs`, `Services/AccessTokenChecks.cs`, `Services/HubTicket.cs`, `Services/RetentionSweeper.cs`; app `lib/feature/auth/`, `lib/core/network/token_refresh_service.dart`, `secure_token_storage.dart`

## 1. Purpose
Who a caller is and for how long: account creation (trainee or trainer), sign-in, token
rotation, password reset, email confirmation and change, and account deletion.

## 2. Scope
In: everything under `api/auth`, refresh tokens, session versions, the hub ticket.
Out: consent wording and age rules (`LEGAL`), the app's handling of a dead session
(`NET`), licence creation details (`LIC`), what deletion removes from stores (`LEGAL`,
`PHOTO`, `AVATAR`, `PREM`).

## 3. Domain model
- **User**: `Email` (stored lower-case), `UserName`, `PasswordHash` (BCrypt),
  `DateOfBirth`, `HealthConsentAt`/`HealthConsentVersion`, `SessionVersion`,
  `EmailConfirmedAt`, `AvatarId`, `ProfileImageUrl` (accepted, never rendered).
- **RefreshToken**: `TokenHash`, `ExpiresAt`, `RevokedAt`, `ReplacedByTokenId`, `Browser`.
- **PasswordResetToken** (hashed, 15 min), **EmailConfirmationToken** (7 days),
  **EmailChangeToken** (`NewEmail`, 24 h). All single-use (`ISingleUseToken`).
- **AccountType** at registration: trainee or trainer.

## 4. Requirements

**Registration**
- AUTH-R1 `POST api/auth/register` SHALL refuse a request without the current consent
  version (`LEGAL-R1`) and a date of birth under the minimum age (`LEGAL-R4`).
- AUTH-R2 WHEN `accountType` is trainer, registration SHALL create a Free `TrainerLicence`
  (`ITrainerLicenceRepository.CreateFreeAsync`) in the same call; no other path SHALL
  create one (`LIC-R1`).
- AUTH-R3 Registration SHALL send a confirmation email; nothing SHALL be refused for an
  unconfirmed address (the rule is gentle).

**Sign-in and tokens**
- AUTH-R4 Login SHALL cost a BCrypt check for an unknown username too.
- AUTH-R5 Login SHALL be rate-limited per address (`PLAT-R9`) and per account (`PLAT-R10`).
- AUTH-R6 An access token SHALL live `Jwt:AccessTokenMinutes` (default 60) and carry the
  user's session version as `sv`; a missing `sv` reads as 0.
- AUTH-R7 A refresh token SHALL live `Jwt:RefreshTokenDays` (default 30), or 24 hours WHEN
  sign-in came from a browser (`Origin` present); `Browser` SHALL be inherited by every
  rotation, renewed by use.
- AUTH-R8 A refresh SHALL spend its token by a conditional update inside the issuing
  transaction, never a read then a write. Reuse of a spent token SHALL revoke the chain.
- AUTH-R9 A token whose `sv` is older than the user's SHALL be refused within 30 s with the
  Bearer challenge; a token newer than an instance's cached copy SHALL make it re-read,
  never be refused.
- AUTH-R10 Ending every session SHALL go through `RevokeRefreshTokensAsync`, which bumps
  `SessionVersion` on the tracked user so a pair issued afterwards carries the new value.
- AUTH-R11 WHERE the caller is a browser, the chat hub SHALL be opened with a 60-second
  ticket (`POST api/chat/hub-ticket`) valid only on `/hubs/chat` and carrying the session
  version; phones send the access token as a header.

**Password**
- AUTH-R12 A password change SHALL revoke every refresh token and return a new pair the app
  must store; a reset SHALL revoke every refresh token.
- AUTH-R13 A reset token SHALL be stored hashed and expire after 15 minutes; requesting one
  SHALL replace any earlier one.
- AUTH-R14 A password change or reset SHALL cancel a pending email change.
- AUTH-R15 The reset link SHALL reach the Android app only through an `intent:` naming
  `com.forgeform.app` (the web app elsewhere), with the token in the URL fragment, never via
  `forgeform://`. The emailed link SHALL point at the App Link only once `RESET_LINK_URL`
  is set.

**Email**
- AUTH-R16 Only proof SHALL set `EmailConfirmedAt`: the confirmation page's POST (never its
  GET), a confirmed email change, or the migration.
- AUTH-R17 The resend cap SHALL be counted from the token table (1-day budget window).
- AUTH-R18 The app SHALL learn it should ask for confirmation from the status answer
  (`emailUnconfirmed`), never the login response.
- AUTH-R19 The email address SHALL change only through `POST api/auth/email-change`
  (password required): a link to the new address applied by the page's POST, a notice to
  the old address, and every session revoked. `PUT api/auth/profile` SHALL NOT change it.
- AUTH-R20 Lookups by email SHALL ignore case.
- AUTH-R21 A changed date of birth SHALL be checked against the minimum age.

**Deletion**
- AUTH-R22 `DELETE api/auth/account` SHALL cancel subscriptions first (`PREM-R12`) and keep
  the account (503 `subscription_not_cancelled`) if that fails; it SHALL delete the user's
  store prefixes (photos, avatar) before the user, logging and continuing on store failure.

**Logging and housekeeping**
- AUTH-R23 Security log lines SHALL be `auth.*` with the user id only (no email, no token).
- AUTH-R24 `RetentionSweeper` SHALL delete expired tokens only, never a revoked one still
  inside its lifetime (reuse detection needs it), and device tokens unseen for 90 days.

## 5. Invariants
- AUTH-I1 The email address is a credential (`docs/security-medium-findings.md`).
- AUTH-I2 A refresh in the background isolate would trip reuse detection; the background
  isolate never refreshes (`docs/auth-session-expiry.md`, `NET-R5`).
- AUTH-I3 Two changes to `OnTokenValidated` need a test through the real wiring
  (`AccessTokenChecks`, shared by `Program.cs` and tests).

## 6. Interfaces
`api/auth`: `login`, `register`, `health-consent`, `profile` (PUT), `email-change`,
`confirm-email` (GET page / POST apply), `email-confirmation` (resend), `verify-email`
(GET page / POST apply), `change-password` (PUT), `account` (DELETE), `forgot-password`,
`reset-password-redirect`, `reset-password`, `refresh`, `logout`; `api/chat/hub-ticket`.
App: `LoginScreen`, `RegisterScreen`, `ForgotPasswordScreen`, `ResetPasswordScreen`,
`HealthConsentGate`, `EmailConfirmationNotice`, `UserSettingsScreen`, `AuthRepository`,
`authProvider` (Riverpod), `sign_out.dart`.

## 7. Non-functional
- Tokens on the device live in secure storage; a browser keeps its refresh token for 24 h.
- `assetlinks.json` must carry the release fingerprint before `RESET_LINK_URL` is set.

## 8. Acceptance criteria
- Given a spent refresh token used again, the whole chain is revoked (AUTH-R8).
- Given a password change on device A, device B's next request after ≤30 s gets 401 with
  the Bearer challenge (AUTH-R9, AUTH-R12).
- Given a GET of the confirmation link, `EmailConfirmedAt` stays null (AUTH-R16).
- Given registration as trainer, exactly one Free licence exists (AUTH-R2).

## 9. Open questions
- Q-AUTH-1 Is the App Link for resets live (fingerprint filled, `RESET_LINK_URL` set), or
  still pending? The spec should say which link production sends today.
- Q-AUTH-2 OAuth: CLAUDE.md says "JWT/OAuth/RBAC already in place", but no external
  identity provider sign-in exists in the controllers. Is social sign-in planned, or should
  "OAuth" be dropped from the description?

## 10. Sources
`docs/security-low-findings-auth.md`, `docs/security-medium-findings.md`,
`docs/email-confirmation-and-app-links.md`, `docs/auth-session-expiry.md`,
`docs/legal-compliance-eu-de.md` §17/§19, `docs/onboarding-and-roles.md`.
