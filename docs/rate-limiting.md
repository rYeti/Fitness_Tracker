# Rate limiting: what each limit is keyed on, and why that is the whole design

A walkthrough of how the API limits requests, written to be read on its own. It
starts from a review that found six problems, explains why none of them was
visible to the compiler or to a green test suite, and ends with the rules the
rework leaves behind.

The short version: **a rate limit is a counter plus a key, and the counter is
the easy half.** Every defect here was a key that named the wrong thing, a
counter kept in the wrong place, or an endpoint that nobody had attached a
counter to. All three compile, all three answer every request, and all three
pass a test that sends a hundred requests from one address.

Files named below are relative to `FitTracker.Api/` unless they start with
`lib/` or `test/`, which are the Flutter app's.

---

## 1. The limits, in one table

Read this first; the rest of the document is why each row looks the way it does.

| Limit | Keyed on | Counted in | Budget | With N instances |
|---|---|---|---|---|
| `auth` policy: login, register, forgot/reset password, change password, delete account | client address | memory | 5 / minute, one bucket shared by all of these | up to N × |
| `refresh` policy: refresh, logout | client address | memory | 30 / minute | up to N × |
| `invite` policy: join a trainer | client address | memory | 10 / minute | up to N × |
| `webhook`, `revenuecat-webhook` | one global key each | memory | 300 / minute | up to N × |
| Everything else (global limiter) | user id when signed in, else client address | memory | token bucket: 300, refilling 5 a second | up to N × |
| Chat `SendMessage` / `SendMessageV2` | user id | memory | token bucket: 100, refilling 1 a second | up to N × |
| Failed logins | the typed username, normalised and hashed | **Postgres** | 10 / 15 minutes | exact |
| Password-reset requests | the typed email, normalised and hashed | **Postgres** | 3 / hour | exact |
| Wrong password on change-password / delete-account | user id | **Postgres** | 5 / 15 minutes, one budget for both | exact |
| Attachment upload URLs | uploader id | **Postgres** | 200 and 1 GiB declared, per rolling 24 hours | exact |

"Up to N ×" is the honest reading of an in-memory count on Cloud Run; §5 says
why that is acceptable for those rows and not for the others.

Where it lives: policies and the 429 shape in `RateLimiting/RateLimits.cs`, the
address in `RateLimiting/ClientAddress.cs`, the account limits in
`Services/AccountThrottle.cs`, the hub's in `Hubs/ChatSendRateLimitFilter.cs`,
the attachment quota in `ChatAttachmentService.MintUploadAsync`.

---

## 2. Every user was probably one bucket

The original limiter was correct in the way a unit test would check it:

```csharp
partitionKey: httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown"
```

Five requests a minute per address. Send six from one machine and the sixth is
refused. It reads well, it compiles, and it does exactly what it says.

What it says is not what was meant. On Cloud Run the process never talks to a
user. It talks to Google's front end, which terminates TLS and forwards every
request over one internal hop. `RemoteIpAddress` is that hop's address, the
same for everyone. The address the user really came from is in the
`X-Forwarded-For` header, which nothing in the API or the Dockerfile read.

So the `auth` policy was not "5 logins, sign-ups and reset requests per minute
per user". It was very likely **5 per minute for the whole app**. Two people
signing in during the same minute were competing for the same five slots, and a
script sending six requests a minute would have kept every real user out.

I could not confirm this against production from a development session, and
the doc should not claim it did. The reasoning is standard Cloud Run behaviour,
and §9 says how to settle it with one log line and a curl.

### Why nothing failed

There was no failing input. Every request got an answer; the limiter was doing
its job on the key it was given; a test that sent requests "from one address"
saw the expected 429 on the sixth. The case that was wrong, **two different
callers reaching the server through the same peer**, is not one a test
produces by accident, because a test host has no front end. It has to be built
on purpose.

### The fix, and the one detail that matters

`ClientAddress.AddClientAddressFromForwardedHeaders` configures ASP.NET Core's
forwarded-headers middleware, and `Program.cs` runs it first in the pipeline,
before HTTPS redirection and before the limiter, so everything downstream sees
the caller's address in `RemoteIpAddress`. The limiter itself sits between
authentication and authorization: after, so "per user" knows the user; before,
so a flood of requests with no token or a bad one is limited by address instead
of being answered 401 for free.

The detail that matters is **which entry of the header**. A proxy chain reads
like this:

```
X-Forwarded-For: <whatever the client sent>, <what Google saw>
```

Each proxy *appends* the address of whoever connected to it. The client controls
everything to the left; only the last entry was written by infrastructure we
trust. The middleware's default is to read from the right, but only as many
entries as `ForwardLimit` allows, and it is easy to get wrong in the other
direction: many guides say "take the first entry", which is the caller's own
claim. A caller who sets `X-Forwarded-For: 1.2.3.4` and gets a new bucket per
request has just turned the limiter off.

With `ForwardLimit = 1` the last entry is the only one read. Two tests pin both
halves: entries a caller puts in front change nothing (six requests with six
different spoofed fronts are still one bucket), and they do not split
someone else's bucket either.

If a load balancer is ever put in front of Cloud Run it appends too, and the
right limit becomes 2. `ClientAddress` says so where the number is set.

### Why it is switched on only on Cloud Run

`KnownProxies` and `KnownNetworks` are cleared, because Google's front-end
addresses are not published and change. That is safe only where nothing but the
front end can reach the process. Run the API locally, or in a container with a
port published, and there is no front end to strip the header: any caller can
send `X-Forwarded-For` and pick its own bucket.

So the middleware is registered only when `K_SERVICE` is set (Cloud Run sets it
on every service, and nothing else here does), and startup logs which mode it
chose, in the same style as the CORS, FCM and R2 lines. A test pins that the
header is ignored without it.

### What was deliberately not forwarded

Only `X-Forwarded-For`. Not `X-Forwarded-Proto`, and above all not
`X-Forwarded-Host`. `ForgotPassword` builds the reset link from
`Request.Scheme` and `Request.Host`; forwarding the host would let a caller
choose the domain inside the reset email the API sends to their victim. That is
a classic host-header-injection hole, and it is not what this change is for.
The cost is a known one: behind Cloud Run `Request.Scheme` is `http`. It was
that way before and is out of scope here.

### IPv6 and the /64

`ClientAddress.PartitionKey` folds an IPv4-mapped IPv6 address back to IPv4 (the
same host over a different socket) and keys every other IPv6 address by its
/64. A device is normally given an entire /64, so a key on the full address lets
it start a fresh bucket by changing the last 64 bits, which costs nothing.

---

## 3. An address is not an account

Fixing §2 makes the per-address limits mean what they said. It does not answer
the second problem, which is a different question.

`AuthService.LoginAsync` checks a password with BCrypt. The only throttle was
per address. An attacker with a thousand addresses gets five guesses per minute
from each, against the *same* account: five thousand a minute, none of them ever
refused. `forgot-password` had the same hole pointed at an inbox: many addresses
can each ask for a few reset emails to one victim.

A limit keyed on the thing being attacked closes both. `AccountThrottle`
counts:

- **failed logins per typed username**: 10 in 15 minutes;
- **reset requests per typed email**: 3 in an hour;
- **wrong passwords on signed-in endpoints per user**: 5 in 15 minutes (§4).

Three decisions in it are not obvious:

**The key is the typed text, whether or not the account exists.** If only real
usernames could trip the limit, the 429 itself would be a way to test which
usernames are real, the enumeration `ForgotPasswordAsync` already goes out of its
way to avoid ("return true to avoid user enumeration"). So a name nobody has is
limited identically, and a test asserts that.

**The key is hashed, and never the text.** People type their password into the
username field, and a failed login is precisely when they do. A table of "who
failed to log in" that stored raw text would be a table of near-misses of real
passwords. The row holds a SHA-256 of the trimmed, lower-cased text.

**A blocked attempt is refused before the password is checked, even if it is
the right one.** The tempting version counts failures but lets a correct
password through. Then guessing at full speed still works: the attacker's
lucky guess is simply accepted. A limit that admits the answer once you have it
is not limiting anything. It also means a blocked request costs no BCrypt.

### What this costs, said plainly

Someone who knows your username can lock *you* out of password sign-in for
fifteen minutes by failing on purpose. Every account limit is a denial-of-service
lever on the account, and there is no version without one. It is kept small on
purpose: only failures count, the window is short, nothing is permanent, and the
owner still has password reset, which has its own limit and is keyed on a
different thing.

### Where it is checked

`AuthController` orchestrates it, and `IAuthService` is unchanged. The service
answers "is this password right"; whether an attempt is *allowed to ask* is a
transport-level question, and putting it in the controller keeps the service
testable without a clock.

---

## 4. The endpoints with no limit at all

The review's third finding was a list, and the list falls into three kinds.

**Endpoints that check a password on every call.** `change-password` and
`delete-account` are behind sign-in, so the per-address limit was never on them
and nothing else was. Someone holding a stolen *access token*, which lives an
hour and is precisely what a stolen phone or a leaked log gives them, could
guess the account password as fast as the server would answer. They now sit
under the `auth` policy *and* share one Postgres budget of five wrong passwords
per fifteen minutes. One budget, not two, because they are the same guess:
splitting them would let an attacker alternate and get ten. A test also pins
that a blocked `DeleteAccount` with the *right* password deletes nothing.

**`refresh` and `logout`.** They need no sign-in. The tokens are 256 random
bits, so guessing one is not a risk. The reason to limit them is cost: every
call is a database lookup, and an anonymous endpoint that hits the database
should not be free to hammer. They get a looser `refresh` policy (30 a minute),
looser because the app legitimately refreshes on any 401 and a real user on a
bad connection can retry.

**Endpoints that cost money, and everything else.**

- *Attachment upload URLs.* `MintUpload` had a per-file size cap and no cap on
  how many. A presigned URL costs nothing to mint, so the R2 bill had no ceiling.
  There is now a per-uploader rolling-day quota: 200 uploads and 1 GiB of
  *declared* bytes (`Attachments:DailyUploadCount` / `DailyUploadBytes`), counted
  in Postgres. The query excludes the id being minted, which is what keeps the
  client's retry-with-the-same-id contract working at the cap: a retry counts as
  itself, not as a second upload. The refusal is a 429 with a `Retry-After` for
  when the oldest counted upload leaves the window.
- *SignalR sends.* The rate limiter is HTTP middleware. It sees a hub
  connection once, at negotiate, and never the invocations inside it. So
  `SendMessage` and `SendMessageV2` had no limit whatever. A hub filter
  (`ChatSendRateLimitFilter`) applies a token bucket per user. The burst of 100
  is sized so that an offline outbox replayed on reconnect, which is sequential
  and stops at the first failure, never reaches it; the refill is far above
  anything typed. A refused send throws a `HubException`, which the client
  already treats like any failed send: the row stays pending and replays with the
  same message id.
- *Everything that needs sign-in*, sync included. A global limiter is keyed on
  the user id (read through `ClaimsPrincipal.TryGetUserId`, per the claims rule)
  and falls back to the address before sign-in. It is a ceiling, not a shaping
  tool, and it is deliberately loose: the sync engine sends one DELETE per row
  and the console refetches on a schedule, and the ceiling must never be
  something a healthy client reaches.

---

## 5. Why some limits are in Postgres and the rest are not

Every in-memory limiter lives inside one process. Cloud Run may run many, and
each keeps its own count. A limit of 5 a minute is really 5 a minute *per
instance*, and every deploy or scale-down resets it. That is what the review's
fourth finding says, and it is true.

The question is which limits that hurts.

For an abuse guard on a *per-address* budget, it barely does. An attacker who
benefits from N instances gets N× a small number, and the requests still land on
random instances, so reaching every bucket takes effort. The doc's table says
"up to N ×" rather than pretending; the number is not what it looks like, and
the reader deserves to know that.

For a limit on *guesses at one account*, it does. That is the limit an attacker
distributing their requests is *designed* to run into, and an in-memory count
gives them N× as much room for free. The same goes for anything that costs
money. Those are the rows marked "Postgres": exact across instances, unaffected
by deploys.

Rejected alternatives:

- **Redis (Memorystore).** Makes every limit exact. Also a service to run, pay
  for and keep available, for a problem the account limits already solve where
  it hurts. It is the right move if the in-memory limits ever need to be exact;
  nothing needs that today.
- **Everything in Postgres.** A database write on every request, including the
  ones that are refused, would let a flood turn into database load, which is
  the outcome a limiter exists to prevent. Only the low-frequency, high-value
  checks earn a row.
- **Documenting and leaving it.** Cheapest, and it would have left a distributed
  password-guessing attack with N× room. Rejected for the account limits.

`AuthThrottleEvents` is one small table (`Kind`, hashed `Key`, `At`), indexed on
`(Kind, Key, At)` for the check and `At` for the sweeper. `AuthThrottleSweeper`
deletes anything older than the longest window once an hour, so a username
sprayed once does not leave a row forever.

### The check is not atomic, and that is a decision

The account limits are check-then-insert. Attempts that arrive at the same
instant can each see "under the limit" and each insert, so a burst can overshoot
by roughly its own concurrency. A serialisable transaction or an advisory lock
per key would close that, at the price of a lock on every login. The overshoot
is bounded by the per-address limit and by the fact that BCrypt makes each guess
slow, and it does not compound. It is recorded here so nobody discovers it and
wonders whether it is a bug.

---

## 6. The client did not know what a 429 was

`classifyAuthError` mapped 401, and 400 during registration, and everything else
to `unknown`. A rate-limited login therefore showed "Something went wrong.
Please try again." **which is the worst possible advice**: trying again is what
keeps the limit shut. Combined with §2, users would have had failed sign-ins
with no explanation, and the natural reaction to "try again" is to do it faster.

Now:

- The server sends `Retry-After` (whole seconds, rounded up, never below 1: `0`
  would tell a client to retry at once) **and** `{ "error": "rate_limited",
  "retryAfterSeconds": n }` in the body. Both the rate limiter's `OnRejected`
  and the Postgres-backed limits answer through the same helper
  (`RateLimits.TooManyRequests`), so the client learns one shape.
- `AuthFailure.rateLimited`, from status 429. `retryAfterOf` reads the header and
  falls back to the body. The message says "Try again in 5 minutes" when it
  knows, and "wait a moment" when it does not (a proxy's 429 says nothing usable).
  Whole minutes, rounded up: "0 minutes" reads as "go ahead".
- Every place a user can hit the limit says so: sign-in and register (through
  `AuthState.retryAfter`), forgot-password, change-password, and the delete-account
  dialog, where "check your password" would have been the wrong advice.
- Change-password used to show *nothing* on failure. A wrong current password
  looked like the button doing nothing. It shows the failure now.

The API has no localization and never receives `Accept-Language`, so the
server sends a code and a number and the app supplies the words, in both
`intl_en.arb` and `intl_de.arb`, as every other refusal already does.

**Sync.** `_pushDeletions` fires one DELETE per queued row. When one is refused
with 429 the rest would be refused too, and sending them anyway only keeps the
limit shut, so it now stops and leaves them queued; the next run continues. A
row is removed from the queue only when the server answered, so nothing is lost.

---

## 7. Why nothing caught any of it, and what does now

Nothing in `FitTracker.Api.Tests` mentioned rate limiting. Deleting an
`[EnableRateLimiting]` attribute would have failed nothing: the endpoint would go
on working, unlimited, and a limit that is silently absent is indistinguishable
from a limit that is never reached.

The new tests are each aimed at one of the ways this went wrong.

| Test file | What it stops |
|---|---|
| `RateLimitingPipelineTests` | Two callers behind one peer sharing a bucket; a spoofed `X-Forwarded-For` front entry escaping or splitting a bucket; the header being trusted off Cloud Run; a refusal without `Retry-After`; the global limit being shared between users. Built on a real ASP.NET Core `TestServer` pipeline with the real policies. |
| same file, `Program_runs_forwarded_headers_first…` | The two orderings a compiler and a green suite cannot see: forwarded headers *after* the limiter re-keys everything on the front end; the limiter *before* authentication makes "per user" read nobody. |
| `RateLimitAttributeTests` | An `[EnableRateLimiting]` being deleted or mistyped, and a **new anonymous endpoint shipping with no limit**: it walks every controller action, and one that needs no sign-in must be limited or listed in a short exemptions table *with a reason*. |
| `AccountThrottleTests` | Everything in §3 and §4, through the real `AuthController` and `AuthService` on a real database and a clock the test moves. |
| `ChatSendRateLimitFilterTests` | Sends over the burst; both send methods sharing one budget; users independent; joins and reads never limited; the filter's method names still matching the hub's. |
| `ChatAttachmentControllerTests` | The count cap, the byte cap, retry-at-the-cap, users independent, old uploads not counting, and the `Retry-After`. |

Two of those were checked the way that matters for a test that guards
something: I removed an attribute, and I raised `ForwardLimit` so a caller's own
entries were trusted, and the tests failed. A guard that has never been seen to fail has not
been shown to guard.

`RateLimitAttributeTests` follows the pattern already used by
`Nothing_else_in_the_api_reads_a_callers_claims`: a rule stated in prose is only
true while something enforces it, and it is enforced by a test that reads the
code the rule is about.

---

## 8. Rules this leaves behind

1. **A limit is a key plus a counter. Test the key with two different callers who
   share whatever the server actually sees.** A test from one address proves the
   counter and says nothing about the key.
2. **Read `X-Forwarded-For` from the right, one entry, and only where a proxy you
   control writes it.** The left is the caller's own claim.
3. **Key a limit on the thing being attacked.** A per-address limit stops one
   machine; an account limit stops many. Passwords and inboxes need the second.
4. **A limit's answer must not depend on whether the account exists,** and its
   key must never be the raw text a user typed.
5. **Count in the database what an attacker gains from spreading across
   instances or what costs money; keep the rest in memory** and say in the doc
   that the ceiling is N×.
6. **A new endpoint that needs no sign-in needs a policy.** The attribute test
   fails until it has one or an exemption with a reason. A new endpoint that
   checks a password also needs the shared wrong-password budget
   (`AccountThrottle.PasswordCheckBlockedForAsync`).
7. **The rate limiter does not see hub invocations.** A new hub method that
   writes or costs money needs its own filter.
8. **Every refusal is a 429 with `Retry-After` and `{ error, retryAfterSeconds }`,**
   and a client that can hit one says how long to wait rather than "try again".
9. **Never forward `X-Forwarded-Host` or trust it for a link.** The reset email
   is built from `Request.Host`.

---

## 9. Verifying it on production, and what is still open

The claim in §2 is reasoning from how Cloud Run works. Settle it with the real
service after this deploys:

1. The revision's startup log should contain `Rate limiting: running on Cloud
   Run — the client address is the last X-Forwarded-For entry.` If it says
   `not on Cloud Run` instead, `K_SERVICE` was not set and nothing has changed.
2. From your own connection, send six wrong logins in a minute:

   ```
   for i in 1 2 3 4 5 6; do
     curl -s -o /dev/null -w "%{http_code}\n" -X POST "$API/api/Auth/login" \
       -H 'Content-Type: application/json' \
       -d '{"username":"nobody","password":"x"}'
   done
   ```

   Expect `401` five times and then `429`, with `Retry-After` on the last
   (`curl -i` to see it).
3. While that connection is refused, sign in normally from a phone on mobile
   data. It must still work. That is the check that would have failed before.
4. Optionally, compare `httpRequest.remoteIp` in Cloud Run's request log with
   what the API logs as the client address; they should now agree.

**Still open, on purpose:**

- **A shared address shares a bucket.** Everyone behind one office or mobile
  carrier NAT shares the 5-a-minute `auth` budget, and it is one budget across
  all of login, register, forgot/reset password, change-password and
  delete-account. It is far better than the whole app sharing it. The numbers are
  constants in `RateLimits.cs` if real traffic shows they are tight.
- **A presigned upload still cannot enforce its size.** The quota counts the
  *declared* length. The real size is checked lazily, when the download URL is
  minted (`MintDownloadAsync`), as it was before. A caller who declares 1 KB and
  uploads 1 GB is caught then, not at upload.
- **The in-memory limits are still per instance.** See §5.
- **The account limits can overshoot under concurrency.** See §5.
- **A refused send counts as a failed replay attempt on the client,** and a
  message that fails `maxReplayAttempts` times is marked failed. The burst is
  sized so a normal outbox never gets there; a client that deliberately outruns
  the limit will see failed messages, which is the intent.
- **`X-Forwarded-Proto` is not forwarded** (§2), so the reset link's scheme is
  still `http` behind Cloud Run.
