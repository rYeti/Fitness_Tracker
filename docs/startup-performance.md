# Why the app took ten seconds to open, and how a start is measured now

> November 2026. On the owner's Android phone, a cold start after the app had
> been closed for a while took roughly 5–10 seconds to the first usable screen,
> and another 3–5 seconds until real data replaced the skeletons. A warm start
> (the app was in memory) took under a second. The Trainer Console in the
> browser felt the same. This document explains why, what the first round of
> fixes changed, and how the next round is meant to be decided: from numbers,
> not guesses.

## 1. Two different "cold starts"

The complaint was "it's slow on a cold start". That phrase hides two separate
events, and the bad case is when both happen at once:

| Term | What happened | What it costs |
|---|---|---|
| **App cold start** | The OS killed the app's process; Dart `main` runs from the top. | Opening (and once, encrypting) the database, the exercise seed check, restoring the session. |
| **API cold start** | Cloud Run had scaled the API to zero instances; the first request starts one. | Booting .NET, JIT-compiling, opening the database pool and the startup `Migrate()` check, before the request is even read. |

A user who opens the app in the morning gets both. A user who reopens it a
minute later gets neither, and the app feels instant. That is exactly the
pattern the owner reported, which is the first clue that the slow part was not
the app's own work but **something the app waited for before it drew anything.**

## 2. What the start was actually waiting on

`main()` in `lib/main.dart` does a few things before `runApp`. Most of them
were already careful (date formatting for two locales only, push and
notifications deliberately not awaited, the 1.2 MB food seed deferred). One was
not:

```dart
await container.read(authProvider.notifier).restoreSession();
```

`restoreSession` read the stored session and, if the access token had expired,
**renewed it over the network right there**, before the first frame. The access
token is short-lived, so after a few hours away it has always expired: every
morning start made a network call before drawing anything. And that network
call was the first request to an API Cloud Run had shut down overnight, so it
waited for a .NET instance to boot.

Then, once the app was up, the gates that decide what a signed-in user sees
(`TrainerConsoleGate`, `ProfileSetupGate`, `HealthConsentGate`) waited on
`AccessProvider.roleResolved`. That flag was set in a `finally` *after* the
status answer had already notified listeners, so the gates did not hear it
until the next notify, which came only after the RevenueCat calls
(`configure` / `logIn` / `getCustomerInfo`) and seven saved-setting writes, one
after another. On a phone, "role known" therefore meant "RevenueCat finished",
which has nothing to do with the role.

### Why nothing reported either

Both were correct programs. The compiler can't tell an `await` that must
happen before the first frame from one that merely used to, and every test of
`restoreSession` passes whether the renewal takes 5 ms or 5 s. The gate bug
was a matter of *ordering*: `_roleResolved = true` ran, just one notify too
late. A test that awaits `initialize()` to the end sees the flag set and the
listeners notified, and passes. Only a stopwatch on a real start shows either,
and the app had no stopwatch. That is why §5 exists.

## 3. What changed

### 3.1 The session is shown at once and renewed behind the first frame

`AuthNotifier.restoreSession`
(`lib/feature/auth/presentation/providers/auth_provider.dart`) no longer waits
on the network. When the stored access token has expired and a refresh token
exists, it sets the stored user as the state straight away and starts the
renewal in `sessionRenewal`. When the renewal answers:

| Renewal outcome | What happens |
|---|---|
| `refreshed` | The new user and tokens are stored and become the state. |
| `failed` (offline, timeout, 5xx mid-deploy) | The stale session stays, as before: a start without Wi-Fi is not a sign-out. |
| `sessionEnded` (the server refused the refresh token) | `TokenRefreshService` clears the session and fires `onAuthExpired`; `main.dart`'s listener signs out and opens the login screen. |

The one behaviour that changed for the user: a refresh token the server refuses
used to send the user straight to login. Now they see the app for the moment
the renewal takes, then land on login. That costs one confusing second for a
rare case (a token revoked or more than its lifetime old) and buys several
seconds on every ordinary morning start.

**The renewal goes through `TokenRefreshService`, never
`_authRepository.refresh` as the old code did.** That is the non-obvious part.
With the first frame no longer waiting, the first screen's requests go out on
the old token, get a 401, and `ApiClient`'s interceptor renews too. Two
renewals spending the same refresh token would trip the server's reuse
detection, which revokes the whole token chain and signs the user out
everywhere. `TokenRefreshService.refreshIfNeeded` shares one in-flight renewal
between every caller, so the start renews exactly once however many requests
join it. `test/auth/restore_session_test.dart` pins the behaviour: the session
is shown before the server answers, the renewal then stores the new tokens, and
a refused refresh token ends the session through `onAuthExpired`. The sharing
itself is `TokenRefreshService`'s and is pinned by
`test/core/network/api_client_session_test.dart`.

The `onAuthExpired` listener in `main.dart` is now registered **before**
`restoreSession`, because the renewal it starts can be the refresh that fails.

`AccessProvider.initialize` takes its bearer token as a `FutureOr<String>`:
`main.dart` hands it the token as it stands once `sessionRenewal` settles. The
cached flags are still restored at once (so a returning trainer's console
draws from cache), and RevenueCat starts at once; only the `/status` call waits
for a token that will be accepted. Sign-in and registration pass a plain
string, as they always did.

### 3.2 "Role known" is announced with the role

`AccessProvider._checkTrainerClient` sets `_roleResolved = true` *before*
`applyStatusPayload` notifies, and on failure sets it and notifies itself. The
gates now open the moment `/status` answers, whatever RevenueCat is doing. The
seven saved-setting writes after the checks run together (`_persistFlags`):
each is a platform-channel round trip, and none depends on another.

### 3.3 The profile pictures are read once

`PostAuthHome` and the console shell both call `AvatarProvider.load()` on the
same frame of a start, which was two `GET api/Avatar` requests for the same
list. A call made while a read is in flight now joins it. The limit is noted in
the code: a reload asked mid-read gets the read already running, which began
before whatever prompted the reload. For a list of profile pictures that is a
fair trade; for anything that decides access it would not be.

### 3.4 The API starts with more CPU

`deploy.yml` deploys with `--cpu-boost`: Cloud Run gives an instance extra CPU
while it starts, which is exactly when .NET is JIT-compiling and the startup
`Migrate()` check runs. It is free. `min-instances=1` (keeping one instance
always warm) would remove the API cold start entirely, at roughly €10–20 a
month; it was deliberately left for the numbers to justify. Moving `Migrate()`
out of startup into a deploy step was also left: it changes how a framework
upgrade is checked (`docs/security-rate-limits-and-dotnet10.md`) and is only
worth it if the timing shows the check is a real share of a cold start.

### 3.5 The console's bundle is compressed

The console's `nginx.conf` had no compression, so `main.dart.js`, the CanvasKit
and sqlite wasm and the fonts went to the browser at full size: several
megabytes that gzip to about a third. Static files under `no-cache` are
revalidated on every start, and a changed file (every deploy changes
`main.dart.js`) comes again in full. `gzip on` with the bundle's types fixes
that, but `gzip_types` matches the `Content-Type` nginx sends, and its
`mime.types` has no entry for `.ttf` or `.otf`: the fonts went out as
`application/octet-stream` and would have stayed uncompressed under a list that
names `font/ttf`. A font location with its own `types` block sends the right
type (at server level that block would replace the whole map). A compression
rule is checked by the response's `Content-Encoding`, not by the config. The API already compressed its JSON (`ApiResponseCompression`); the
bundle was simply the other server.

## 4. What was looked at and left

| Suspect | Why it waits |
|---|---|
| Running `GET api/TrainerClient/status`'s five queries in parallel | They are key lookups on our own tables (`IsEntitledAsync` reads a table, it doesn't call RevenueCat). EF's `DbContext` can't run two queries at once, so parallel means extra contexts or one hand-merged query, for perhaps 5–10 ms on a warm instance. `Server-Timing` will show if it matters. |
| Roster and KPIs each building the same aggregate | Deliberate in `docs/trainer-console-loading.md` §11. Revisit only with numbers. |
| The SQLCipher key check (and the one-off encrypting copy) running synchronously on the main isolate | Moving it is delicate (`docs/device-encryption-and-pinning.md`). The `database open` mark below says whether it is worth it. |
| The browser database written whole after every change by the legacy drift web backend (in IndexedDB since `docs/web-database-storage.md`) | A real migration (drift's WASM/OPFS backend). Measure on a large account first. |
| Deferred loading of the console's code on the web, and `sql-wasm.js` loaded synchronously in `index.html` | Bundle-shape changes; the gzip fix comes first, then the network tab decides. |

## 5. How a start is measured now

### 5.1 The app: `BootTimeline`

`lib/core/utils/boot_timeline.dart` prints one line per startup step, counted
from the first line of `main`, in release builds too:

```
[boot] 0ms main
[boot] 310ms database open
[boot] 318ms exercise seed
[boot] 330ms session restored
[boot] 512ms first frame
[boot] 2840ms session renewed (refreshed)
[boot] 3105ms status answered
[boot] 3390ms roster loaded
[boot] 5210ms initial sync
```

(Illustrative numbers.) On a phone: `adb logcat | grep "\[boot\]"`. In the
browser: the console. Nothing leaves the device, so it needs no consent.

Each step prints once per process: `roster loaded` and `initial sync` recur
during a session, and only the first is the one a start waits for. The time
from the OS launching the process to `main` (the native splash, loading the
Dart VM) is not in it; Android's own `ActivityTaskManager: Displayed …` line in
logcat gives that.

The gap between `first frame` and `session renewed` is the API cold start plus
the network. If it is seconds long in the morning and a few hundred
milliseconds a minute later, that is the case for `min-instances=1`.

### 5.2 The API: `Server-Timing`

`FitTracker.Api/Services/ServerTiming.cs` adds a header to every response:

```
Server-Timing: app;dur=84.2, db;dur=61.0;desc="4 queries"
```

`app` is the time from the middleware (just after the security headers) to the
response starting; `db` is the sum of every SQL command the request ran, failed
ones included, and how many. It is time to *execute*: EF's duration for a reader
ends when the reader opens, so reading a large result set's rows counts under
`app`, and a request heavy on `app` with few queries may still be the database's.
The browser's devtools show it in a request's Timing tab, and the gap
between what the client measured and `app` is the network and, on a cold
instance, the boot. The database half comes from `ServerTiming.DbTime`, a
command interceptor every context registers in `AppDbContext.OnConfiguring`
(like `SyncChangeInterceptor`, so a context built anywhere gets it). The total
lives in an `AsyncLocal` the middleware sets, because EF runs inside the
request's async flow and so finds that request's box and no other's. A context
used outside a request (startup, a sweeper) finds none and counts nothing.
`ServerTimingTests` pins that a response reports its own request's queries and
nobody else's.

The header gives away little that isn't already there: anyone can time a
response from outside, and the split between database and API time says
nothing about whose data it was.

## 6. The lesson

**An `await` before the first frame is a promise that nothing else matters
until it finishes.** Each was reasonable when written (the old renewal was
there so the first screen's requests had a good token), and each turned into a
wait on something far slower than its author pictured: an API that had gone to
sleep. Before awaiting anything in `main` or behind a gate, ask what it waits
on in the worst case, not the usual one, and whether the screen could be drawn
from what is already on the device while it finishes.

The second lesson is about flags: **a flag is announced by the notify after it
is set, not by being set.** `_roleResolved = true` in a `finally` read as "done",
but a listener only learns of it at the next `notifyListeners()`, and the next
one was seconds away.

And the third is why §5 exists: performance is measured, not inferred. The
repo had already learnt this once, when PCAPdroid showed that TLS handshakes,
not requests, were most of a start's data (`docs/mobile-data-usage.md` §10).
The next round of fixes is chosen from the boot timeline on the owner's phone
and the `Server-Timing` of a cold morning request.
