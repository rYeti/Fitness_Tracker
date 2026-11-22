# Client networking — spec

Prefix `NET` · Status: as-built 2026-11-22 · Code: `lib/core/network/` (`api_client.dart`, `api_error.dart`, `token_refresh_service.dart`, `secure_token_storage.dart`, `server_config.dart`, `shared_http_adapter*.dart`, `api_pins.dart`, `api_pinning*.dart`), `main.dart` background dispatcher

## 1. Purpose
How the app talks to the API: one HTTP stack, token attach and refresh, the decision that a
session has ended, error parsing, and certificate pinning on phones.

## 2. Scope
In: `ApiClient` interceptors, `TokenRefreshService`, `RefreshOutcome`, the session-ended
latch, `sharedHttpAdapter`, pinning, server URL config.
Out: what the API does with tokens (`AUTH`), SignalR transport (`CHAT`).

## 3. Domain model
- `RefreshOutcome`: refreshed, try later, never (session over).
- `ApiError`: one reader for the API's error code and message (`PLAT-R1`).
- Pins: GTS Root R1–R4 public keys, production host only.

## 4. Requirements
- NET-R1 Every Dio that talks to the API SHALL use `sharedHttpAdapter` (one connection
  pool); a bare `Dio()` SHALL NOT be created.
- NET-R2 The base URL SHALL come from `--dart-define=FORGE_API_URL=` when set; review
  builds SHALL NOT edit `serverUrlDefault`.
- NET-R3 WHEN a response is 401 **with** `WWW-Authenticate: Bearer`, the app SHALL try one
  refresh; a 401 without the challenge SHALL be treated as an ordinary refusal (chat answers
  bare 401 for "not your conversation").
- NET-R4 IF a refresh answers "never", THEN the client SHALL latch: every later request
  SHALL be refused locally, and the app SHALL return to sign-in. A per-row `catch` SHALL NOT
  swallow a dead session.
- NET-R5 The background isolate SHALL NOT refresh; it SHALL check expiry before starting
  and skip the run if the access token is expired.
- NET-R6 `isSignedIn` SHALL ask the auth provider each time, never a value captured at
  launch.
- NET-R7 Errors SHALL be parsed in one place (`api_error.dart`); screens SHALL show a
  specific message, never a raw exception.
- NET-R8 WHERE the platform is Android or iOS and the host is production, TLS SHALL be pinned
  to the root keys in `api_pins.dart`; SignalR SHALL use the same pinned adapter.
- NET-R9 A new root pin SHALL be added before the CA changes; the pins SHALL be reviewed
  before their review date.
- NET-R10 WHEN change-password returns a new token pair, the app SHALL store it (`AUTH-R12`).

## 5. Invariants
- NET-I1 One phone sent 250 rejected pushes because each row caught its own 401
  (`docs/auth-session-expiry.md`).
- NET-I2 Each extra Dio was a new TLS handshake (~7 KB); 24 of them made most of a 294 KB
  start (`docs/mobile-data-usage.md` §10).
- NET-I3 A stale pin set breaks every installed build (`docs/device-encryption-and-pinning.md`).

## 6. Interfaces
`ApiClient` (two instances in `sl`), `BaseApiService`, `TokenRefreshService.refreshIfNeeded`,
`SecureTokenStorage`, `ServerConfig`.

## 7. Non-functional
- Measure start-up data on a phone (PCAPdroid); the request log never sees handshakes.

## 8. Acceptance criteria
- Given an expired refresh token, the first 401-with-challenge latches and no further
  request leaves the device (NET-R4).
- Given a bare 401 from chat, the session stays signed in (NET-R3).

## 9. Open questions
- Q-NET-1 What is the pins' current review date, and who owns the reminder now that no test
  fails on it?

## 10. Sources
`docs/auth-session-expiry.md`, `docs/mobile-data-usage.md` §10,
`docs/device-encryption-and-pinning.md`, `docs/e2e-playwright.md`,
`docs/codebase-architecture-review-2026-10.md` §11.
