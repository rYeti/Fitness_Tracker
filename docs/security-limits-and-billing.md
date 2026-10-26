# Limits and billing: five holes in the anonymous edges

A security audit read the API's source and flagged five places where an
anonymous caller, or a lost message from a payment provider, could change who
gets Pro or who can sign in. This document walks through each: what was wrong,
why the compiler and a green test suite had nothing to say about it, what was
changed, what was rejected, and the rule each one leaves behind.

All five live at the edges of the API, where requests arrive before anyone has
authenticated: the Stripe and RevenueCat webhooks, and the login, registration,
password-reset and invite endpoints. That is not a coincidence. The edges are
where the code has to decide *who* a request is from with the least information,
and every one of these bugs is a wrong answer to that question.

Line references are to the commit that introduced this document.

| Lead | What an outsider could do | Fix |
|---|---|---|
| L07 | Keep a cancelled trainer licence entitled for ever, if one webhook went missing or two arrived in the same second | A healthy status expires with `CurrentPeriodEnd` + grace; a tied cancellation stands |
| L08 | Receive a deleted user's store subscription by registering their old username | An account id in a RevenueCat event decides; a username is only a fallback for customers that never knew one |
| L09 | Lock every user out of login with five bad passwords | On Cloud Run the limiter keys on the client's address, not on Google's front end |
| L10 | Make Stripe's and RevenueCat's real deliveries fail with 429 | The webhooks have no rate limit; their signature guards them |
| L21 | Make the API buffer 30 MB per request, unauthenticated | Each webhook action takes at most 256 KiB |

---

## 1. A licence that never ended (L07)

### What was wrong

A trainer's licence mirrors their Stripe subscription. Stripe tells the API
about every change by webhook, `LicenceStateMachine.Apply`
(`Services/SubscriptionSnapshot.cs`) copies the new status onto the
`TrainerLicence` row, and `TrainerLicence.IsEntitled` reads it:

```csharp
Status is Active or Trialing || (GraceEndsAt is DateTime grace && grace > DateTime.UtcNow)
```

That expression trusts the row to be current. It is current only if every
webhook arrived, and arrived in order. Two ways to break that were open.

**The tie.** Stripe can deliver events out of order, so `Apply` ignores an event
older than the last one it applied (`LastStripeEventAt`). But Stripe stamps an
event's `created` to the *second*, and the guard was `snapshot.EventTime < last`.
An event from the same second always applied. When a subscription is cancelled
outright, an `updated` event still showing `active` and the `deleted` event
showing `canceled` can share a second. If the `deleted` one landed first, the
`active` one landed second, won, and closed the grace window. The licence was
Active again, with nothing left to change that.

**The lost event.** Stripe retries a failed delivery for three days and then
gives up. If the delivery that cancels a subscription never lands (an outage
longer than that, a misconfigured endpoint, the API-version mismatch described
in `docs/trainer-licensing.md`), the row says Active indefinitely. A paid
licence gives Pro to the trainer and every client on their roster, so this is
not one free account but up to a hundred.

### Why nothing caught it

Both are about time and about messages that do not arrive. A unit test feeds
the state machine the events it chose, in the order it chose, a minute apart
(`DateTime.UtcNow.AddMinutes(1)` is all over `LicenceStateMachineTests`). Nobody
writes the test where the same second appears twice, or where the last event is
missing, because a test is a story about what happens, and these are stories
about what doesn't.

### The fix

`IsEntitled` now bounds a healthy status by the period Stripe promised:

```csharp
(Status is Active or Trialing
    && (CurrentPeriodEnd is not DateTime end || end + GracePeriod > DateTime.UtcNow))
|| (GraceEndsAt is DateTime grace && grace > DateTime.UtcNow)
```

`CurrentPeriodEnd` is the last moment Stripe has said the trainer paid for.
When a subscription renews, Stripe sends `customer.subscription.updated` with
the new period, so on a working endpoint the date is always in the future for an
Active licence. The 14-day grace period on top is the slack: it covers a renewal
whose webhook is days late, which is not the trainer's fault, without inventing
a second constant. A licence with no period at all (every Free licence, which
Stripe never sees) is not bounded, so Free trainers keep their console.

In `Apply`, a tie no longer revives a cancellation. When the event is from the
same second as the last one, the licence is Canceled, the event is about the
*same* subscription, and it would make it anything other than Canceled, it is
ignored. Stripe documents `canceled` as terminal: that subscription never becomes
active again. A *different* subscription id (a trainer who resubscribes) is not
held back, and an ordinary checkout where `incomplete` and `active` share a
second still applies, because only a cancellation is sticky.

### What was rejected

- **Re-fetching the subscription from Stripe on every `customer.subscription.*`
  event**, as checkout and invoice events already do. It answers "what is true
  now" and makes ordering moot. It also adds a network call to Stripe inside
  every webhook, which cannot be tested offline and would turn a Stripe API
  hiccup into a 500 and a retry storm. The tie rule plus the period bound close
  the same holes with no new call. If the period bound ever proves too blunt,
  re-fetching is the next step.
- **Breaking ties by event id.** Stripe's ids are random, not ordered.
- **Breaking every tie pessimistically** (an unhealthy status always wins).
  That would strand an `incomplete` → `active` checkout in the same second in
  PastDue, and the trainer would lose Pro 14 days later for nothing.
- **Bounding by `CurrentPeriodEnd` with no slack.** A renewal webhook that is an
  hour late would cut a whole roster off at midnight.

The rules that were not touched: grace is started and never extended, the
licence goes read-only after grace and nothing is deleted, and Free is never a
downgrade target. `proEndsAt` still reports only `GraceEndsAt`, so a client is
not warned during the backstop window. That window only exists when a webhook
has been lost, which is an operational failure to fix, not a state to design
copy for.

**The rule:** *a status copied from someone else is a claim about the past.
Store when it stops being true and read it as expired after that, and never let
a message from the same instant undo a terminal state.*

---

## 2. A username is not an identity (L08)

### What was wrong

RevenueCat tells the API about a user's own store subscription. Its events
name the customer by `app_user_id`, plus `original_app_user_id` and `aliases`.
The current app logs into RevenueCat with the account id, but every customer
created by a build before that fix is keyed by **username**, and RevenueCat
cannot rename a customer (`docs/revenuecat-self-managed-pins.md` tells that
story). So `RevenueCatService` resolved each id in turn: as an account id if it
parsed as a GUID, otherwise as a username.

Usernames are freed when an account is deleted. Picture alice, a legacy
customer whose RevenueCat record knows both `alice` and her account id. She
deletes her account. Someone else registers `alice`. Her store subscription
renews, and the event says `app_user_id: <alice's old id>`,
`original_app_user_id: alice`. The old id resolves to nobody, so the code moved
on to `alice`, found the *new* account and gave it Pro, paid for by a person who
no longer exists in the system.

Account deletion does ask RevenueCat to forget the customer
(`SubscriptionCanceller.ForgetRevenueCatCustomerAsync`), but only when
`RevenueCat:SecretApiKey` is configured, and it is optional.

### Why nothing caught it

Each id was checked to name a real user, which is the check that looks like
safety. The test suite proved that a username resolves and an alias resolves.
Nothing asked whether it resolved to the *right* user, because in a test
fixture a username only ever belongs to one account. The bug needs history: a
deletion, then a registration, then an event. The type system sees two strings.

### The fix

`ResolveUserIdAsync` now takes every id the event names and ranks them. If any
of them is an account id, account ids decide: the first one that still exists
wins, and if none exists the customer belonged to a deleted account and the
event is dropped with a warning naming the ids. Only a customer that has never
known an account id (a legacy user who never ran a build after the fix) is
matched by username.

That also fixes a quieter ordering bug: before, a username in `app_user_id` was
tried before an account id in `aliases`, so if the username had passed to
someone else, the stranger got the subscription even though the event named the
real owner's id. Two tests pin both cases
(`RevenueCatWebhookTests.ADeletedAccountsEventDoesNotReachWhoeverTookItsUsername`,
`AnIdOutranksAUsernameThatNamesSomeoneElse`).

### What is left, and needs a decision

A legacy customer who **only** ever knew their username, deleted their account
while `RevenueCat:SecretApiKey` was unset, and whose username was then
re-registered, can still be matched to the newcomer. Closing that needs one of
two product decisions:

- **Reserve deleted usernames** (never let a deleted account's username be
  registered again). Simple and complete, but it is a visible change to
  registration and a small amount of personal data kept after deletion, which
  `docs/legal-compliance-eu-de.md` would need to cover. A hash of the username
  would do.
- **Stop matching by username for accounts created after the client fix
  shipped** (1.0.2+23). Any account newer than that never created a
  username-keyed customer with a current build, but an old build still installed
  on a phone could, so the cut-off is a judgement call.

Meanwhile, set `RevenueCat:SecretApiKey` in production: `deploy.yml` already
warns when it is missing, and the deletion logs a warning each time it is
skipped.

**The rule:** *an identifier that can be reissued is a fallback, never a
tiebreaker. When a stronger id is present, it decides, including when it says
"nobody".*

---

## 3. One bucket for everyone (L09)

### What was wrong

The `auth` (five a minute) and `invite` (ten a minute) rate limits were keyed on
`Connection.RemoteIpAddress`. On Cloud Run, TLS ends at Google's front end and
every request reaches the container over a connection *from the front end*. The
address the container sees is Google's, not the user's, and it is shared. So the
"per-client" limit was, as far as anyone can tell from the code, one bucket for
the whole world: five failed logins from anyone, and every user in the world
gets 429 on login, registration and password reset for the rest of the minute.
That is not a limit, it is a lockout switch.

The legal review had already flagged this (`docs/legal-compliance-eu-de.md`
§10, item 6) and left it open.

### Why nothing caught it

Locally, Kestrel faces the client directly, and every developer's request comes
from 127.0.0.1, which is one bucket and is also one person. The bug exists only
with a proxy in front, which no test and no laptop has. The lead could not be
confirmed from production logs here (this work never touches a deployed
system), so the test reproduces the shape: every request arrives from one peer
address, and two different clients are told apart only by `X-Forwarded-For`.
Before the fix, the second client got 429.

### The fix, and the trust choice

`ApiRateLimits.UseClientAddressFromCloudRun` (`FitTracker.Api/ApiRateLimits.cs`)
runs ASP.NET Core's forwarded-headers middleware first in the pipeline, set up
like this:

| Setting | Value | Why |
|---|---|---|
| `ForwardedHeaders` | `XForwardedFor` only | The address is all the limiter needs. Forwarding the scheme would change what `UseHttpsRedirection` and the security headers see; that is a separate decision |
| `ForwardLimit` | `1` | Google's front end *appends* the address it accepted the connection from to whatever `X-Forwarded-For` the client sent. Only that last entry is Google's word; everything before it is the client's own claim. Reading one entry from the right takes Google's and ignores the rest |
| `KnownNetworks`, `KnownProxies` | cleared | By default the middleware trusts only loopback peers. The front end's peer address is not documented as a fixed range, and on Cloud Run nothing else can reach the container, so any peer is the front end |

`Program.cs` installs it only when `K_SERVICE` is set, which Cloud Run sets for
every service. Off Cloud Run (a laptop, the e2e suite's local API, any other
host) there is no guarantee a proxy wrote the header; whoever connects could
send one and pick a fresh bucket each time, so the header is ignored and the
peer address stays the key. A test pins each half: a forged prefix
(`10.9.9.9, 203.0.113.10`) still lands in `203.0.113.10`'s bucket, and off Cloud
Run a different header buys nothing.

The policies themselves moved from `Program.cs` into
`ApiRateLimits.AddApiRateLimits` unchanged, so a test server runs the real ones
rather than a copy.

### What to check after deploying

The test proves what the code does with a header; it cannot prove what Google
sends. After the deploy, compare a request's `httpRequest.remoteIp` in Cloud
Run's request log with the address the API logs or limits on. If an external
load balancer is ever put in front of Cloud Run, it appends its own address
after the client's, and `ForwardLimit` would have to become 2 (and the 429s
would say so: everyone in one bucket again).

### What was rejected

- **`ForwardLimit` unset or larger, and reading the leftmost entry.** The
  leftmost entry is whatever the client typed. Keying a limit on it lets an
  attacker rotate it per request and never be limited at all, which is worse
  than the bug.
- **Trusting the header everywhere.** Same problem on any host without a
  proxy.
- **A configuration flag.** `K_SERVICE` is set by the platform that creates the
  condition being handled, so there is nothing to forget to configure.

**The rule:** *a rate limit is only as good as its key. Behind a proxy, the
peer address is the proxy, and a forwarded header is trusted only as far as the
hop you know wrote it.*

---

## 4. A limit anyone could spend (L10)

### What was wrong

Each webhook had its own fixed-window policy: 300 requests a minute, partitioned
on a constant (`"stripe-webhook"`, `"revenuecat-webhook"`). The comment
explained why it was global rather than per IP: Stripe retries in bursts from
many addresses. But a constant key means one bucket shared by *everyone who
POSTs to the URL*, and the URL is public by necessity. Three hundred unsigned
requests a minute (each answered 400 or 401, almost free to send) used every
permit, and Stripe's genuine delivery got 429. Stripe retries, the attacker
keeps going, and three days later Stripe gives up: the subscription change never
lands. That is L07's "lost event" on demand.

### Why nothing caught it

The limiter ran before the signature check, by design of ASP.NET Core's rate
limiting middleware, which knows nothing about the endpoint's own
authentication. And no test had ever sent a webhook through the pipeline at all;
the webhook tests call the service directly.

### The fix

The webhooks have no rate-limit policy. What protects them is the signature
(Stripe's HMAC, checked by `EventUtility.ConstructEvent`) or the shared secret
(RevenueCat's header, compared in constant time), both checked before anything
is read from or written to the database, plus the body limit in the next
section. A forged request costs the API one bounded read and one hash.

The test sends 300 forged deliveries and then a genuine one to each webhook
through the real controllers and the real limiter, and expects 200.

### What was rejected

- **Spending a permit only after the signature verifies.** The rate-limiting
  middleware cannot see the result; the controller would have to acquire a
  permit by hand. And a limit on *verified* deliveries throttles only Stripe,
  which is exactly the traffic that must never be throttled.
- **Partitioning by client IP.** Better than a constant, but it would depend on
  L09's reading of Cloud Run's headers being right; if it were wrong, everyone
  would share one bucket again and this bug would return silently.

**The rule:** *a shared bucket on an anonymous endpoint is a switch anyone can
flip. If the endpoint authenticates the caller cheaply, let the authentication
be the gate.*

---

## 5. 30 MB before the signature (L21)

### What was wrong

Both webhook actions begin with `new StreamReader(Request.Body).ReadToEndAsync()`.
The signature can only be checked against the whole body, so the read has to
come first. But nothing bounded it except Kestrel's default
`MaxRequestBodySize` of about 30 MB, so any caller could make the API allocate a
30 MB byte stream and a 60 MB string (UTF-16) per request, unauthenticated. With
L10's rate limit gone, that bound matters more.

### The fix

`[RequestSizeLimit(256 * 1024)]` on each `Handle` action. Kestrel refuses a
larger body with 413 when the action first reads it; with a `Content-Length`
over the limit, the read throws before a byte is buffered. A real Stripe event
carrying a subscription or an invoice is a few to a few tens of kilobytes, and a
RevenueCat event is smaller still; 256 KiB is roomy for those and a hundredth of
the old ceiling. A test sends a 100 KiB body to show a large real event still
fits.

**For the coordinator:** this is a per-action limit on the two webhook actions
only. Kestrel's global limit is unchanged (the 30 MB default).

The 413 test runs on real Kestrel at a loopback port, because the in-memory test
server does not implement the body-size feature and would silently ignore the
attribute. It sends `Expect: 100-continue`, so the client waits for the server's
answer instead of pushing 25 MB into a connection the server has already
refused.

### What was rejected

- **Lowering Kestrel's global limit.** Other endpoints have their own needs
  (batch pushes are bundle G's), and the risk here is specific to endpoints
  that read before they authenticate.
- **A bounded reader in the controller.** It works, but duplicates what the
  attribute and Kestrel already do, in two places.

**The rule:** *an endpoint that must read before it can authenticate gets a
body limit sized to what the real sender sends, not the server's default.*

---

## The general lesson

Every one of these was a question of *who*, answered with something that looked
like an identity and wasn't: a status that was true when it was written, a
username that had been someone else's, a proxy's address, a constant, and a body
whose sender was unknown until it had been read in full. None is visible to the
compiler, because all of them are correct types holding the wrong meaning, and
none was visible to the tests, because a test fixture has one user per name, one
event per minute, no proxy and no adversary. The tests added here each put one
of those back: a tie, a recycled name, a shared peer, a flood, a large body.
