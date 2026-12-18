# Session expiry: 250 requests to learn one fact

One phone, one evening, in the API's request log: 250 × `POST api/ScheduledWorkout`
→ 401, and a scatter of 401s on other endpoints. Nothing else. No bad payloads,
no 5xx, almost no data moved. The phone's sign-in had expired, its token refresh
no longer worked, and it was still pushing — every pending row, one request each,
every one refused — and its user had never been sent back to the login screen.

The server was behaving. The phone was not, in four separate places, and each
one by itself explains part of the log. This document is what was wrong, why
nothing failed, and the rules the fix leaves behind.

Line references are to the commit that introduces this document.

---

## 1. What "the session ended" is supposed to do

The client keeps two tokens. The access token is short (60 minutes,
`Jwt__AccessTokenMinutes`) and rides on every request. The refresh token is long
(30 days) and is redeemed at `POST api/auth/refresh` for a new pair. When a
request comes back 401, `ApiClient`'s error interceptor asks
`TokenRefreshService` to renew, and retries once if it worked.

A session *ends* when renewal can never work again: the refresh token is expired,
revoked (logout elsewhere, or the server's reuse detection — see
`AuthService.RefreshAsync`), or simply gone. At that point the contract is: clear
the stored session, fire `onAuthExpired`, and `main.dart` resets auth state and
shows the login screen. (Since December 2026 it does that with
`AppRouter.showRoot(signIn: true)`, which rebuilds the router's own `/` page;
the `pushAndRemoveUntil(LoginScreen)` of §2.4 removed that page and let the
next push build a second app under the first. See
`docs/agent-tester-findings-2026-12.md` §3.)

That contract was implemented. The trouble is everything around it.

## 2. Four gaps, one symptom

### 2.1 A run that cannot tell a row failure from a session failure

The push is written, correctly, so that one bad row does not block the others:
`syncScheduledWorkouts` wraps each row in `try/catch`, logs, and moves on. So do
about forty other sites in `core/sync/`. For a validation error on one row that is
exactly right.

For "your token is dead" it is exactly wrong. Every row fails for the same reason,
and the loop dutifully tries the next. With 250 pending sessions that is 250
requests. In the foreground the first 401 triggers a refresh that also fails, the
session is cleared and announced — and the other 249 requests then go out with no
`Authorization` header at all, each getting its own 401, each asking
`refreshIfNeeded`, which finds no refresh token and returns `false`, silently.

### 2.2 A background task that cannot renew and never checks

`_backgroundSyncDispatcher` builds its client with `allowTokenRefresh: false`, on
purpose: that isolate has its own `TokenRefreshService`, and two isolates
refreshing at once can present an already-rotated refresh token, which the server
reads as theft and answers by revoking the whole chain. So the background task
never refreshes.

But access tokens live an hour and the task runs once a day. Unless the user
happened to have the app open in the hour before, the task starts with a token
that is already dead, and sends every pending row into a 401 — daily, for as long
as the phone is not opened, because only opening the app can renew anything.
This is the "keeps trying" half of the log.

### 2.3 No refresh token was not a failure

`_doRefresh` started with `if (refreshToken == null || refreshToken.isEmpty)
return false;` — the same `false` as "the network blinked". A phone holding an
access token and no refresh token is permanently unable to renew, yet it stayed
"signed in": every request 401'd, nothing was cleared, nothing was announced.

### 2.4 A router that remembered the wrong moment

`isSignedIn` was `user != null || widget.hasToken`, and `hasToken` was captured
once, at launch. After the session ended the provider said *signed out* and the
captured flag still said *signed in*, so the router did too. The expiry listener's
`pushAndRemoveUntil(LoginScreen)` hid this until the next thing navigated — a
chat-notification tap, a deep link — which resolved `/` to the signed-in app with
no session behind it. `hasToken` was always equal to what the provider held at
launch, so the `||` could never add a correct `true`, only a stale one. It is
gone.

## 3. Why nothing noticed

| Gap | Why the compiler was silent | Why the tests were silent |
| --- | --- | --- |
| Per-row catch | `catch (e)` is valid for any `e` | Sync tests fail *one* request or a 409; none fails *every* request |
| Background isolate | It is just a function that returns `true` | It runs in another isolate, on a timer, in a process the suite never starts |
| No refresh token | `bool` has two values, and three situations needed telling apart | Refresh tests covered 401 and success, not "nothing stored" |
| Stale `hasToken` | A `bool` parameter is type-correct forever | Router tests start signed in or signed out, never *become* signed out |

The shape of the mistake is the same in each: **a signal collapsed into a value
that could not carry it.** `bool` could not say "never" as distinct from "later".
A `catch` block could not say "this is not about the row". A constructor argument
could not say "this was true once". The failure was never in the code that ran; it
was in the information the code was not given.

## 4. The fix, and what it deliberately is not

### 4.1 `refreshIfNeeded` says why (`token_refresh_service.dart`)

It now returns `RefreshOutcome`: `refreshed`, `failed` (try again later — timeout,
dropped connection, 5xx; nothing is cleared) or `sessionEnded` (a 401 from the
refresh endpoint, or no refresh token). A missing refresh token with an access
token still stored now clears and announces, like a 401 would; with nothing
stored, the session was already ended and announced, so it does not announce
twice.

### 4.2 `ApiClient` stops asking once it knows (`api_client.dart`)

When a request's 401 is the end of the session, the client latches. While it is
latched, any request except `api/auth/*` is refused **locally** with a synthetic
401 — the same shape callers already handle — so the row stays dirty and the run
ends without touching the network.

Two decisions are not obvious from the diff:

**How the client knows, where it cannot refresh.** The background isolate never
gets a refresh verdict, so it needs another signal. It uses the response's
`WWW-Authenticate: Bearer …` header, which ASP.NET's JWT middleware sets when it
rejects a token. It cannot simply treat every 401 as fatal, because controllers
also return a bare `Unauthorized()` for things that are not the token's fault —
`ChatController` does it for "you are not in this conversation" (lines 39 and
69), on a perfectly good session. A bare 401 carries no challenge header, so the
two are distinguishable. (Rejected alternative: treat any 401 as session-ending.
One mis-addressed chat request would have latched the client and stopped every
later push in that run.)

**Per instance, keyed on the token.** Every sync run builds its own `ApiClient`,
so the latch resets for free and a dead session costs one request per *run*. A
long-lived client (push registration holds one) also has to recover when the user
signs in again; it does so by remembering which token ended the session and
reopening as soon as the stored token differs. (Rejected alternative: a global
flag on `TokenRefreshService`. It would need its own reset on login, register,
switch-account and sign-out, and forgetting one is a user who signs in and is
refused with no request ever sent.)

What this does **not** do: it does not edit the forty catch sites. They are
correct about rows, and forty edits are forty chances to miss one. The latch sits
below them, where every request passes.

### 4.3 The background task does not start with a token it cannot renew (`main.dart`)

If the cached session's `expiration` has passed, the task returns without
syncing. If the device clock is wrong or the cache unreadable it tries anyway and
the latch ends the run after one request.

### 4.4 The router asks the provider, only (`main.dart`)

`isSignedIn` is `rootContainer.read(authProvider).user != null`. `MyApp.hasToken`
is removed.

## 5. What this leaves undone

The background task still only works within an hour of the app having been used,
because it still cannot refresh. Fixing that properly needs a lock shared by both
isolates that re-reads the refresh token *inside* the lock before redeeming it. A
mistake there is not a failed sync; it is reuse detection signing out every user
whose phone raced. That is a separate change, and this one is deliberately the
part that is safe on its own.

Expiry also does not wipe the local database. The same person signing back in
should get their pending rows pushed, and a *different* person is already handled
by the wipe in `login_screen.dart` on user change.

## 6. The rules this leaves behind

1. **A catch that swallows a per-item failure must not be the only place a
   run-wide failure is noticed.** If every item can fail for one shared reason,
   something below the loop has to know the reason.
2. **A result that callers branch on is an enum, not a `bool`,** as soon as two of
   its "false" cases deserve different reactions.
3. **A 401 is not a verdict on the session.** The JWT challenge header is. Read
   that, not the status code, when deciding a token is dead.
4. **State captured at startup is a snapshot.** Anything that can change while the
   app runs — who is signed in, for one — is asked for each time.
5. **A background worker that cannot renew a credential must check it before
   starting,** not discover it row by row.

## 7. Verification

`test/core/network/api_client_session_test.dart` runs the real interceptors
against a loopback `HttpServer` (a stubbed client would step around exactly what
is under test): five pushes against a dead token reach the server once; the same
five against a bare 401 reach it five times; a foreground client refreshes once,
ends the session once and stops; a lone access token is ended rather than left to
401; a fresh sign-in reopens a latched client; `api/auth/*` still passes while
latched; and a 503 from the refresh endpoint ends nothing.

## 8. Later: the renewal at start moved behind the first frame

`restoreSession` used to renew an expired access token before `runApp`, through
`_authRepository.refresh`. Since November 2026 it shows the stored session at
once and renews in `sessionRenewal`, through `TokenRefreshService` like every
other renewal, so the 401s of the first screen's requests join it rather than
spending the refresh token a second time (reuse detection would revoke the
chain). A refused refresh token now ends the session through `onAuthExpired`,
whose listener `main.dart` registers before the restore. See
`docs/startup-performance.md` §3.1.
