# Self-managed nutrient pins: why premium had to grow a server side first

## The gap

The Trainer Console's micronutrient feature (merged as PR #83) made the "Tracked
nutrients" picker coach-driven. `TrainerClientService.GetMyNutrientPinsAsync`
returns a trainer's saved pins for their client, or a fixed default
(fibre/sugar/sodium) for anyone else — including a premium user who has no
trainer at all. That's not an oversight so much as a scope boundary the first
version of the feature never crossed: every existing caller of the "who am I
tracking for" question already had a trainer relationship to ask about. A
solo premium user with nobody to curate pins for them was simply never a case
the code considered, and they were stuck on the same three defaults forever
with no way to choose their own.

The obvious fix — let a premium user pick their own pins — needs a "is this
user premium" fact the server can act on. That fact didn't exist for a plain
user. `AccessProvider.hasPremiumAccess` on the client is `_isPremium ||
_proFromLicence`. `_proFromLicence` is a real server computation
(`TrainerLicence.GrantsPro`/`DerivesProAsync`), but it only exists for a
trainer or a trainer's client. `_isPremium` is set entirely from the device:
`Purchases.getCustomerInfo()` reads RevenueCat's local cache and the app
trusts whatever comes back (`access_provider.dart:257-274`). The API had zero
visibility into it — there was no RevenueCat reference anywhere in
`FitTracker.Api` before this change.

Building the pins feature directly on that client flag would have compiled,
worked in the happy path, and been wrong in the same way twice already fixed
elsewhere in this codebase: `docs/trainer-console-micronutrients.md` and
`docs/trainer-console-duplicate-rows.md` both describe a client-side check
standing in for a boundary the server never re-verified. A user can set
`_isPremium = true` in their own device's memory trivially (a jailbroken app,
a modified request, a debugger) — nothing stops them, because nothing on the
server ever looks. That's a fact no type system or test suite catches: the
code type-checks and the tests you'd write for the happy path all pass, because
the vulnerability is entirely about what the *caller* controls, not what the
function returns for valid input. So the actual work here wasn't "add a
picker" — it was "give the server a source of truth for third-party premium
that it can independently verify," and only then build the picker on top of it.

## Mirroring Stripe, not inventing a second pattern

`FitTracker.Api` already has exactly this problem solved for a different
premium source: `StripeWebhookController` → `LicenceStateMachine.Apply`
verifies a signed webhook and turns it into `TrainerLicence` state. RevenueCat's
webhook (`RevenueCatWebhookController.cs`) copies that shape on purpose —
anonymous by necessity, all logic delegated to a service, and a pure
state-machine function driving the actual state change — rather than being a
one-off. A second, differently-shaped integration living next to the first one
is a maintenance cost with no offsetting benefit; the two premium sources
being *independent* (see below) doesn't mean they should also be
*differently built*.

One real difference forced a divergence: **RevenueCat has no HMAC signature.**
Stripe signs its payload; you recompute the signature and compare. RevenueCat's
dashboard instead lets you configure an arbitrary shared-secret string that's
echoed back verbatim in the `Authorization` header on every delivery — so the
entire authentication story is a string compare. A naive `==` (or `string.Equals`)
short-circuits on the first differing byte, which leaks the secret's length and
roughly where it diverges through response timing — a real, exploitable
side-channel for a secret an attacker gets unlimited attempts against (nothing
rate-limits guesses at the *webhook auth header itself*; the rate limit is on
event volume, not credential attempts). `CryptographicOperations.FixedTimeEquals`
fixes the timing side of that, but it requires equal-length inputs, and
branching on a length mismatch before calling it reopens exactly the leak it's
meant to close. `RevenueCatService.FixedTimeEquals` hashes both sides with
SHA-256 first — always 32 bytes — so there's no length difference left to leak
before the constant-time comparison even runs.

## Computed liveness, not a stored flag

`RevenueCatSubscription.IsEntitled` is `ExpiresAt is DateTime exp && exp >
DateTime.UtcNow` — computed at read time, never stored. The alternative — a
`bool EntitlementActive` set from the incoming event's type (`RENEWAL` → true,
`EXPIRATION` → false, …) — is the same class of bug `docs/sync-account-switch-duplication.md`
and `docs/chat-timestamps.md` independently found in other features: a derived
value cached instead of recomputed drifts from the thing it was derived from
the moment time passes and nothing re-touches the row. A subscription that
quietly expires on a Tuesday with no further webhook traffic would stay
"active" forever under a stored-bool design, because nothing was ever going to
flip it. Deriving from `ExpiresAt` means expiry enforces itself — the next read
just sees that `ExpiresAt` is in the past, no `EXPIRATION`-event-specific code
path required. `RevenueCatStateMachineTests.APastExpiryComputesNotEntitledWithNoSpecialCasing`
pins exactly this: applying only ever a `RENEWAL`-shaped snapshot with an
already-past expiry produces `IsEntitled == false`, with nothing in the
state machine that special-cases the *reason* it lapsed.

Idempotency follows the same shape as `LicenceStateMachine`: `Apply` only
updates `ExpiresAt` when the incoming event's own timestamp is newer than
`LastEventAt` (`RevenueCatSnapshot.cs`). RevenueCat retries a webhook delivery
on any non-2xx response and can deliver out of order, so both "the same event
twice" and "a stale event after a newer one already landed" have to be no-ops
— confirmed by `ReplayingTheSameEventChangesNothing` and
`AnOutOfOrderEventIsIgnored`.

**`TRANSFER` events are logged and dropped, not handled.** RevenueCat sends
`TRANSFER` when a subscription moves from one `app_user_id` to another —
normally a real scenario (a user reinstalling and buying again under a new
anonymous id before ever logging in). This app's login flow always calls
`Purchases.logIn(serverUserId)` before RevenueCat can attribute a purchase, so
`app_user_id` is expected to always already be the server's own `User.Id` —
`TRANSFER` shouldn't have a live code path to exercise in practice. Handling it
"properly" would mean deciding what happens to a `UserNutrientPin` row that
outlives the account it was for, for a case the actual login flow shouldn't
produce. Silently ignoring it would be worse than either: a class of event
quietly doing nothing, with no record it happened. The `Parse` method logs a
warning and returns null instead, so a `TRANSFER` this app didn't expect shows
up in logs rather than in a bug report six months later.

## Two premium sources that stay siblings, not a merge

`ITrainerClientService.DerivesProAsync` (licence-derived) and
`IRevenueCatService.IsEntitledAsync` (a user's own app-store purchase) are
deliberately never combined into one "is this user premium" method. The
temptation is real — `AccessProvider.hasPremiumAccess` on the client already
ORs together the client-side purchase flag and the server-verified licence
flag, so a server-side `IsPremiumAsync` that ORs the same two things server-side
looks like it'd finish the parity. It would also be scope creep with a real
cost: every other feature gated on `DerivesProAsync` today (the micronutrient
summary lock, for one) would silently start accepting RevenueCat entitlement
too, whether or not that was ever asked for or reasoned through for that
feature. `TrainerLicence.GrantsPro` requiring a *paid* tier and never an
invite-code relationship is a deliberately narrow rule with three regression
tests behind it (see `docs/trainer-licensing.md`) — folding a second,
differently-sourced "yes" into the same yes/no would be exactly the kind of
implicit widening that rule exists to prevent. So `SetMyNutrientPinsAsync` and
`GetMyNutrientPinsAsync` call `_revenueCat.IsEntitledAsync` directly, as one
more branch alongside the trainer-pins branch — one new repository call at the
one call site that needs it, nothing platform-wide.

## The three-way read, and why the write refuses two of three

```csharp
public async Task<List<string>> GetMyNutrientPinsAsync(Guid userId)
{
    var asClient = await _repo.GetActiveRelationshipForClientAsync(userId);
    if (asClient != null)
    {
        var trainerPins = await _nutrientPins.GetPinsAsync(asClient.TrainerId, userId);
        return trainerPins.Count == 0 ? [.. NutrientKeys.Defaults] : trainerPins;
    }

    if (await _revenueCat.IsEntitledAsync(userId))
    {
        var ownPins = await _userNutrientPins.GetPinsAsync(userId);
        return ownPins.Count == 0 ? [.. NutrientKeys.Defaults] : ownPins;
    }

    return [.. NutrientKeys.Defaults];
}
```

A linked client's branch is checked *first* and unconditionally short-circuits
the RevenueCat branch — a client with an active trainer never reaches
`IsEntitledAsync`, even if they also happen to hold their own RevenueCat
entitlement (nothing stops a client from also being a paying app-store
subscriber). `SetMyNutrientPinsAsync` enforces the same ordering as a refusal
rather than a silent no-op: a linked client's write attempt gets
`HasActiveTrainer`, not `NotEntitled` and not quiet success — the caller needs
to know *why* the picker isn't theirs to use, because "your coach manages
this" and "you need Premium" point the user at two completely different next
steps.

`UserNutrientPin` mirrors `TrainerNutrientPin`'s replace-the-whole-set write
(`ReplacePinsAsync`: delete existing rows, insert the new set, one
`SaveChangesAsync`) rather than an incremental add/remove, for the same reason
recorded in `docs/trainer-console-duplicate-rows.md` — toggling a single row
independently isn't safe to make idempotent, replacing the set is.

## The client gate is UX, not enforcement

`food_tracking_screen.dart`'s `_buildTrackedNutrients` computes `canSelfPick =
access.hasPremiumAccess && !access.isTrainerClient` and passes
`_toggleMyPin` as `onTogglePin` only when true — otherwise `null`, which
`TrackedNutrientsCard` already treats as "read-only, hide the picker"
(`tracked_nutrients_card.dart:39-41`, built generically because the Trainer
Console's own card needed the same null/non-null contract). That's exactly
the same relationship the rest of this feature already has between client and
server everywhere else: the client decides what to *show*, `PUT
api/TrainerClient/my-nutrient-pins` decides what's *allowed*. A modified
client that flips `canSelfPick` locally and calls the endpoint anyway gets the
same `HasActiveTrainer`/`NotEntitled` 403 a legitimate client would have
avoided by not showing the button — the picker's visibility is a convenience,
never the boundary.

`_toggleMyPin` mirrors the Trainer Console's own
`NutritionProvider.togglePin` (`nutrition_provider.dart:98-118`): optimistic
local update, persist, revert on failure — chosen so a tap feels instant on
the trainee side exactly as it does on the trainer side, rather than the two
surfaces of the same feature behaving differently for no reason a user could
tell you.

## The webhook that could never match a real user

The design above assumed one fact that turned out to be false: that
`app_user_id` on an incoming webhook would always be the server's own
`User.Id`, because `Purchases.logIn(userId)` is called with it at sign-in.
`RevenueCatService.Parse` was written against that assumption —
`Guid.TryParse(userIdProp.GetString(), out var userId)` failing is treated as
an unparseable/foreign event to ignore, not an error, on the theory that it
can only mean a stray webhook about someone else's app.

It meant something else in practice. `main.dart`'s restore path calls
`accessProvider.initialize(userId: restoredAuth.user!.username, ...)` —
`login_screen.dart` and `register_screen.dart` did the same, from a local
`newUserId` that is also, despite its name, the username. `AccessProvider`
passes that straight into `Purchases.logIn`, so RevenueCat's dashboard has
never recorded a single ForgeForm purchase under a GUID — every `app_user_id`
it has ever seen is a username string. Every webhook event this feature ever
received would hit `Guid.TryParse`, fail, log a warning, and return null. No
`RevenueCatSubscription` row could ever be created for a real purchase, for
any user, ever — a genuinely paying, premium user would still see `not
entitled` on every attempt to pick their own nutrients, indistinguishable
from someone who never subscribed at all. This shipped in the same PR as the
feature it silently broke.

Nothing here was a bug the type system or the test suite could have caught.
`RevenueCatStateMachineTests` and the `TrainerClientService` tests all
construct a `RevenueCatSnapshot`/webhook payload directly with a real `Guid`
already in hand — none of them go through `Purchases.logIn` or exercise what
the client actually sends as `app_user_id`, because nothing in this codebase
had ever needed that value to be anything more specific than "some string
RevenueCat also has," until this feature made the identity of that string
load-bearing. The gap was findable only by asking, for a genuinely-entitled
account, "does this actually work end-to-end" — which surfaced it on the
first real attempt.

**The fix**: the client never had a GUID to give `Purchases.logIn` in the
first place — `AuthResponseDto`/`AuthResponseModel` (the login/register/
refresh/profile-update response) carried a username, email and name, but
never the user's `Id`, even though the JWT it ships alongside already encodes
it as the `sub` claim. Rather than have the client decode its own JWT to
recover an identifier the server already has to hand, `AuthResponseDto`
gained an `Id` field, set once at its single construction site
(`AuthService.IssueTokensInternalAsync`, shared by login, register, refresh
and profile update), and the three call sites that feed
`AccessProvider.initialize` now pass `.id` instead of `.username`.

The account-switch detection in `login_screen.dart`/`register_screen.dart`
(`last_logged_in_user`, wiping the local database when a different account
signs in) deliberately keeps using the username-derived `newUserId` it
already had — that comparison has nothing to do with RevenueCat, and
changing what it's keyed on would only be a second, unrelated identity change
riding on this one. Only the `userId:` argument to `initialize` moved to the
GUID.

A session restored from a cache written before this field existed sees `id:
''` until the next silent token refresh — every refresh response goes through
the same `IssueTokensInternalAsync`, so the cached user JSON self-heals
within one access-token lifetime (`Jwt:AccessTokenMinutes`, an hour by
default) without a migration step.

## What this deliberately doesn't do

- No change to `AccessProvider.hasPremiumAccess` or any other feature reading
  it — `IRevenueCatService.IsEntitledAsync` has exactly one caller
  (`TrainerClientService`), not a platform-wide premium refactor.
- No `TRANSFER` handling beyond the log-and-drop above.

## A fixed client still couldn't reach an already-existing customer

The fix above corrected what the client sends as `app_user_id` — but only
*from that point forward*. It shipped, was deployed, and the very first real
test of it — granting the account's own RevenueCat customer premium from the
dashboard, to confirm a genuinely entitled user now gets recognized —
produced an empty `RevenueCatSubscriptions` table all over again. Same
symptom, different cause, and the second one is the more general lesson:

**Fixing what a client sends next time does nothing for what a third party
already recorded.** The RevenueCat customer being granted premium had App
User Id `Robe••••` — a username, RevenueCat's record of `Purchases.logIn`
calls made by every build shipped before the client fix. That identity isn't
stored anywhere this codebase can migrate; it lives in RevenueCat's own
customer database, keyed by whatever string the SDK was given at the time.
`Purchases.logIn(realGuid)` on a later sign-in creates an *alias* between the
old username and the new GUID — it does not rename the customer or retarget
which id a webhook's `app_user_id` carries for it. The account was, and
remains, "the customer RevenueCat calls `Robe••••`," and every event RevenueCat
sends about them still says so.

`RevenueCatService.Parse` (as it was) knew nothing about this: it read only
`app_user_id`, `Guid.TryParse`d it, and gave up otherwise. For this customer
that GUID parse fails on every single event, forever — not because anything
is still broken about what the client sends today, but because "what the
client sends today" was never the question for a customer that predates
today. The fix that shipped in 1.0.2+23 closed the leak for new subscribers
and left every existing one exactly as unreachable as before.

The general shape of this mistake: **an identifier a third-party system has
already recorded outlives the code path that produced it.** Correcting the
write doesn't retroactively correct what was already written elsewhere, and a
third party's records are not this codebase's to migrate — the fix has to
meet the old identity where it still lives, not just stop producing new ones.
The same trap is why `docs/sync-dangling-references.md`'s retired
`WorkoutExerciseTable` rows are kept rather than deleted, and why
`docs/chat-timestamps.md` treats a pre-epoch date as missing data rather than
assuming every row was written by the current, corrected code.

**The fix**: `RevenueCatService` now resolves a customer id in the order a
real customer's history can actually present it — parse as a GUID and confirm
a user exists with that id; failing that, try it as a username; failing
that, repeat both checks against `original_app_user_id` and each entry of
`aliases`, since an id that doesn't resolve directly might still be aliased to
one that does. Confirming existence (rather than just parsing) also closes a
smaller gap the alias scan would otherwise have widened: a well-formed but
unrelated GUID used to reach `GetOrCreateAsync` and fail on the foreign key as
an unhandled 500; now it's rejected before any database write is attempted.

The other half of why this cost a screenshot instead of a log line: an event
that resolves to nobody has always returned a silent 200 OK (deliberately —
see "Two premium sources that stay siblings" above, a non-2xx would make
RevenueCat retry forever for events that are genuinely someone else's app or
entitlement). That's still correct, but the warning it logged on the way out
used to say only "app_user_id was not a parseable user id" — true, but not
enough to tell "this event is not for us" apart from "this event is for us
and something is wrong," which is what turned a two-line root cause into a
round of screenshots and a dashboard customer-profile inspection. It now
names the event type and the id it tried and failed to resolve.

**Why the tests couldn't have caught either version of this bug.** Both times,
the compiler and the existing suite had nothing to say, and for the same root
reason: nothing in this codebase had ever needed an `app_user_id` string to be
anything more specific than "some identifier RevenueCat also has," until this
feature made *which* identifier load-bearing.
`RevenueCatStateMachineTests` — the only coverage that existed before this
change — never touches `Parse` at all; every test builds a `RevenueCatSnapshot`
directly with a `Guid.NewGuid()` already in hand, so a test suite that was
green throughout is not evidence the resolution logic ever ran. This is what
`RevenueCatWebhookTests.cs` now exists to close: it drives
`HandleWebhookAsync` from an actual JSON payload — the same shape RevenueCat
sends — asserting the username-resolves-to-a-real-user case specifically,
alongside the GUID case, the alias-fallback case, and the two silent-drop
cases (an unresolvable id, a well-formed GUID for nobody) that must stay
silent without throwing.

## What this still deliberately doesn't do

- No change to `AccessProvider.hasPremiumAccess` or any other feature reading
  it — `IRevenueCatService.IsEntitledAsync` has exactly one caller
  (`TrainerClientService`), not a platform-wide premium refactor.
- No `TRANSFER` handling beyond the log-and-drop above; alias resolution
  covers the case this codebase actually hits (an old username-keyed
  customer), not a full reconciliation of RevenueCat's transfer semantics.
- Still no signature/replay protection beyond the shared-secret header — that
  was already RevenueCat's whole authentication story, not something this
  change touches.
- No backfill of historical events. If RevenueCat's own retry window for the
  original grant has already elapsed, the fix makes the *next* event for that
  customer land correctly; it doesn't reach back and construct the row a past
  delivery would have written had resolution worked at the time. Re-sending
  the event from RevenueCat's dashboard delivery log, or re-granting the
  entitlement, produces a fresh one.

## A lifetime grant read as no grant at all

After both fixes above, a Premium user on a German phone still saw the
picker, tapped a nutrient, watched the pin snap back, and read
"Choosing your own tracked nutrients requires Premium." — in English. Three
separate things were wrong, and none of them was the one the earlier
sections were about.

### 1. "No expiry" meant "never", and the server read it as "nothing"

`RevenueCatSubscription.IsEntitled` was

```csharp
ExpiresAt is DateTime exp && exp > DateTime.UtcNow
```

which treats a null `ExpiresAt` as not entitled. The model's own comment said
why that looked safe: "Null means no event has ever been recorded for this
user." But a row only exists because `RevenueCatStateMachine.Apply` wrote an
event to it, and `Apply` copies the event's expiry verbatim — so a null on a
row that *has* an event is not "unknown", it is what RevenueCat sent. And
RevenueCat sends `expiration_at_ms: null` for exactly the entitlements that
never end: a lifetime (non-subscription) purchase, and a "Lifetime" grant made
from the dashboard — which is how an owner turns Premium on for their own
test account. The app, reading the same customer through the SDK, said
Premium; the server, holding the same event, said no.

The two states the old code folded together are told apart by a column the
row already had:

| `LastEventAt` | `ExpiresAt` | Meaning | `IsEntitled` |
|---|---|---|---|
| null | null | no event recorded (a fresh row) | false |
| set | null | RevenueCat said it never expires | **true** (was false) |
| set | future | active until then | true |
| set | past | lapsed | false |

```csharp
LastEventAt != null && (ExpiresAt is not DateTime exp || exp > DateTime.UtcNow)
```

Because the rule is computed at read time (see "Computed liveness, not a
stored flag" above), a row that a lifetime grant already wrote starts counting
the moment this deploys. No migration and no re-grant is needed. That is the
payoff of not storing a derived flag: fixing the derivation fixes every row.

Saying "null means forever" opens one hole: an event that *ends* a lifetime
entitlement, such as a refund, also has no expiry to send.
`RevenueCatService.ParseAsync` closes it where the event is read. A
`CANCELLATION` or `EXPIRATION` with no expiry is stamped as expiring at the
event's own time, so it lands as an ordinary lapse. A subscription's
cancellation always carries an expiry (it means "auto-renew is off, access
runs until then"), so this changes nothing for subscriptions.

**Why nothing caught it.** There was a test for this exact case:
`RevenueCatStateMachineTests.ANullExpiryLeavesTheSubscriptionNotEntitled`.
It applied an event with a null expiry and asserted *not* entitled. The suite
was green because it pinned the bug as the spec. A test written from the code's
assumption ("null means nothing happened") rather than from the third
party's contract ("null means it doesn't expire") can only confirm the
assumption. It is now `ARecordedNullExpiryIsALifetimeEntitlement`, with
`ASubscriptionWithNoEventIsNotEntitled` keeping the fresh-row case.
`RevenueCatWebhookTests` drives both the lifetime grant and its refund
from a raw payload.

The general lesson: when a third party's field is nullable, find out what
*they* mean by null before deciding what yours means. "Missing", "unknown"
and "unbounded" are three different answers that share one value.

### 2. The app's gate had two sources and the server's had one

The picker's gate is `access.hasPremiumAccess && !access.isTrainerClient`,
and `hasPremiumAccess` is `_isPremium || _proFromLicence`. The server checked
only the first. A trainer with a paid licence is a ForgeForm user too, and
uses the trainee app (`onExitConsole`). That trainer saw the picker and got a
403 on every tap, with no way past it. "Two premium sources that stay
siblings" above is about not merging them into one platform-wide method. It
never meant that this endpoint should accept fewer sources than its own
client gate offers.

`TrainerClientService.OwnsPremiumAsync` accepts either source, only for the
caller's own premium: a store entitlement, or their *own* licence's
`GrantsPro`. It is asked only after the active-trainer branch has returned,
so a client never borrows a trainer's licence here (`DerivesProAsync` would
have done exactly that). A Free licence still doesn't count, since
`GrantsPro` requires a paid tier (`AFreeLicenceIsStillNotPremium`).

### 3. The server's English, shown verbatim

`_toggleMyPin` displayed the 403 body's `message`, which the API writes in
English, so a German phone showed English. The body also carries a stable
`error` code (`has_active_trainer`, `not_entitled`). The app now chooses its
own localised string from that code (`trackedNutrientsManagedByCoach`,
`trackedNutrientsNeedsPremium`) and never shows `message`. This is the same
split `trainer_licence_repository.dart` already uses: a code is for
machines, and the words belong to the client, which knows the user's
language. Any server `message` is a developer's note, not UI copy.

### What this still doesn't do

The server still learns about a store purchase only from the webhook. If a
delivery was lost before any of these fixes, nothing re-reads RevenueCat. The
remedy is still to re-send the event from the dashboard or re-grant the
entitlement. A server-side `GET /v1/subscribers/{id}` fallback would remove
that dependency, but it needs a secret API key and an outbound HTTP client
that the API doesn't have today. It is left until a lost event is actually
seen.


## Addendum: why the card looked slow (Food tab, October 2026)

The Food tab reads everything from the local database except one thing: the
pinned nutrients, which come from `GET api/TrainerClient/my-nutrient-pins`.
That request was sent when the tab was first built (the tabs mount lazily),
nothing was kept between launches, and until it answered the screen held
`const []`. An empty list is also what "nothing pinned" looks like, so the
card showed its **empty state** for the length of a cold start's round trip
(the initial sync competes for the connection, and Cloud Run may be starting
an instance), then swapped to the real pins. The server work is two indexed
reads; it was never the slow part. Neither the compiler nor a test could
notice: the value was valid at every moment, only wrong for a few seconds.

What changed:

- `NutrientPinsApi` remembers the last answer per account
  (`nutrient_pins_<userId>` in `SharedPreferences`, the same per-account shape
  as `ProfileSetupPrefs`, so a second person on the phone never sees the
  first's pins). `fetchMyPins` and `setMyPins` write it; `cachedPins` reads it.
- `FoodTrackingScreen._pinnedNutrients` is nullable. Null means "not known
  yet" and shows a skeleton (premium users only; the locked card needs no
  pins). The remembered pins fill it at once and the request only corrects
  them. A failed request keeps what is shown; with nothing known, the card
  falls back to its empty state as before. Pull-to-refresh re-reads the pins,
  so a coach's change reaches the phone without a restart.

The remembered value is a display convenience and never an answer: the server
still decides what is pinned, who may change it and whether the caller is
premium. The rule that outlives this fix: **an empty collection is not a
loading state.** When a value arrives later than the screen that draws it,
give "unknown" its own representation (null, a sealed state), or the screen
will state something false until the answer lands.

## Addendum: Pro bought on a phone, and a browser that couldn't see it (October 2026)

A user who bought Pro in the Android app signed in to the web build and had
none of it. Pressing "Upgrade" answered "No plans available." Both had the same
root: the web build cannot talk to RevenueCat at all. `purchases_flutter`
registers itself on the web and imports a script from `cdn.jsdelivr.net`, and
the Content-Security-Policy in `web/index.html` refuses that script on purpose
(`docs/legal-compliance-eu-de.md` §17.1). So `AccessProvider._checkRevenueCat`
and `getCurrentOffering` return early on the web, `isPremium` stays false, and
the offering is null. `openPaywall` treated a null offering as "the dashboard
has no products" and said so.

The odd part is that the server already knew. Since the first half of this
document, RevenueCat's webhook keeps a `RevenueCatSubscription` row per user,
and `IRevenueCatService.IsEntitledAsync` answers from it. The status endpoint
the app asks on every start (`GET api/TrainerClient/status`) simply never
passed that answer on. On a phone nobody noticed, because the phone asks
RevenueCat itself and the two answers agree.

Neither the compiler nor the tests had anything to say. Every value involved
was valid: `false` is a perfectly good `isPremium`, and `null` is a perfectly
good offering. The bug lived in what each value was *taken to mean* on a
platform where the question was never asked. A `false` that means "nobody
checked" looks exactly like a `false` that means "checked, and no".

### What changed

| Where | Change |
|---|---|
| `TrainerClientStatusDto.ProFromStore` | New. `TrainerClientService.GetStatusAsync` fills it from the subscription repository it already held. |
| `AccessProvider` | Reads `proFromStore`, caches it per account like the other flags, clears it on sign-out. `hasPremiumAccess` is now `_isPremium \|\| _proFromStore \|\| _proFromLicence`. |
| `AccessProvider.canPurchaseHere` | One place that says where the store SDK runs (Android and iOS apps). `_checkRevenueCat` and `getCurrentOffering` use it instead of repeating the platform test. |
| `openPaywall` | Where Pro can't be bought, it opens a dialog saying it is sold in the Android app and unlocks everywhere on the same account, instead of "No plans available". |
| `restorePurchases` | Where the store can't be asked, it re-reads the status from the server, so someone who has just bought on their phone can unlock the browser without reloading. |

`ProFromStore` sits beside `ProFromLicence` in the payload and is not folded
into it. That is the rule from "Two premium sources that stay siblings": a
licence is a deliberately narrow yes, and every server-side gate that reads
`DerivesProAsync` would silently widen if a store purchase were mixed into it.
The client already ORs the sources together for its own gates; the payload
just hands it one more of them.

### What it does not do

- **It does not sell Pro on the web.** Selling from the browser makes ForgeForm
  the seller to a consumer with no store in between, which brings the whole of
  §8b of the legal doc (terms shown before ordering, the withdrawal notice, the
  "zahlungspflichtig bestellen" button, the cancellation button) for a consumer
  product rather than a B2B one. None of those texts exist yet. The likely
  route, when it is wanted, is RevenueCat's own web billing, so the purchase
  lands on the same entitlement and this field reports it with no further
  change.
- **On its own, it is only as current as the webhook.** If
  `RevenueCat:WebhookAuthHeader` is not configured, or RevenueCat cannot reach
  the API, the row never changes and the browser sees nothing until the user
  presses Restore (next section). The API logs a warning at boot when the
  header is missing.

The rule that outlives this: **when a platform cannot ask a question, its
answer is "unknown", not "no".** Either ask somewhere that can answer (here,
the server), or tell the user plainly that the answer lives elsewhere. Showing
the default as though it were the answer is what both halves of this bug were.

## Addendum: a paying customer the server never heard about (November 2026)

The section above gave the browser the server's answer. It left the server's
answer resting on one thing: that a webhook event had landed for this customer
at some point. Several ordinary histories break that. Events sent before the
webhook worked are gone, and so are events dropped by the username bug earlier
in this document, with no backfill ("What this still deliberately doesn't do").
A `TRANSFER` is logged and ignored. For each of these, RevenueCat shows an active
entitlement while the API has no `RevenueCatSubscription` row, and on an annual
plan the next event can be most of a year away.

Such a customer opens the web app and sees "Go Premium". They then do the
reasonable thing and press "Restore purchases", and before this change that only
re-read the same missing row, so a paying customer was told "No active purchases
found for this account." It was worse when the status call itself failed:
`AccessProvider.refresh` swallows failures on purpose, because a cold start
offline should keep its cached flags. A network error therefore read exactly
like a confirmed "no".

Again the compiler and the tests had nothing to say. A missing row is a valid
state, `IsEntitled` correctly returns false for it, and `false` is a valid
answer. No test paired a customer RevenueCat calls entitled with a server that
had never heard of them, because the API's tests had no RevenueCat to ask: its
only input was the webhook. This is the same shape as the previous section, one layer down:
"nobody told us" looked the same as "no".

### What changed

Pressing Restore where the store SDK can't run (web, desktop) now goes one step
further than the database:

```
Restore ─ POST api/revenuecat/refresh ─ GET RevenueCat /v1/subscribers/{userId}
                                             │
              answered: write the row, 204 ──┤── couldn't ask: write nothing, 503
                   │                                      │
   existing status read decides the message     "Couldn't check your purchases."
```

| Where | Change |
|---|---|
| `IRevenueCatService.RefreshFromStoreAsync` | Asks RevenueCat and applies the answer through the same `RevenueCatStateMachine` a webhook uses. True means RevenueCat answered, false means it couldn't be asked. |
| `RevenueCatEntitlementController` | `POST api/revenuecat/refresh`, `[Authorize]`. The user id comes from the token. 204 or 503 `store_unavailable`. |
| `store-refresh` rate limit | 10 a minute per user, because each call makes an outbound request. |
| `AccessProvider.recheckStoreOnServer` | Posts, and returns false on any failure. |
| `restorePurchases` (`paywall_launcher.dart`) | The non-store branch asks first. If that fails it says "Couldn't check your purchases. Try again." and stops; otherwise the existing `refresh` decides the message. The Android and iOS branch is unchanged. |

### Decisions that aren't obvious from the diff

**Only on Restore, never on the status read.** Asking on every status read would
have needed no button at all, but that read gates the console's first paint, so
every start would wait on a third party. There is a subtler cost too:
`GET /v1/subscribers/{id}` *creates* the customer when the id is unknown
(RevenueCat answers 201). Asking on every read would make a RevenueCat customer
of every web user who has never been near a store. A button press limits that
to people looking for a purchase. A one-off backfill over all accounts was
rejected for the same reason: it sends every account's id to a US processor to
heal a handful of customers, who can heal themselves in one click.

**By user id only.** `SubscriptionCanceller` tries the id and the username, but
a `DELETE` of something absent does nothing. A `GET` by username would create a
customer named after someone's username, which is personal data we would have
just sent ourselves. A legacy customer whose phone has signed in since 1.0.2+23
is aliased to the id and is found. One who hasn't is not, and still needs an event or
a re-grant. The `shortcut:` comment in `RefreshFromStoreAsync` records that limit.

**A missing entitlement writes nothing.** The lookup only ever brings good news
or an explicit expiry; it never clears a row because an entitlement is absent.
Only events take Pro away. A wrong "no" here would lock a paying customer out on
the strength of an answer about the wrong customer id, while a wrong "yes" lasts
only until the row's own expiry or the next event. An entitlement RevenueCat
reports as expired *is* written, because that is an explicit statement, and
expired entitlements stay in its dictionary.

**The lookup stamps `LastEventAt` with the current time.** It is the freshest
word available, so a delayed event from before it is correctly ignored by the
state machine's ordering guard, and any real event after it still wins.
`AWebhookOlderThanTheLookupIsIgnored` pins this.

**The expiry is the later of `expires_date` and `grace_period_expires_date`.** A
customer in the store's billing grace period still has access, so reading only
`expires_date` would take Pro away from someone the store has not.

**A new controller, not a new action.** `RevenueCatWebhookController` is
`[AllowAnonymous]` at class level, and in ASP.NET Core that overrides an
`[Authorize]` on an action. Added there, this endpoint would compile and look
protected by the attribute, when the only thing guarding it was the action's own
`TryGetUserId` check. It would also share the webhook's generous rate limit.

### What it does not do

- It needs `RevenueCat:SecretApiKey`, the same optional setting account deletion
  uses. Without it the endpoint answers 503, the user is told the check failed,
  and the webhook remains the only source.
- It heals people who press Restore. A customer who never does keeps waiting for
  their next event.

The lesson: **an integration fed only by events needs a way to ask.** Events tell
you what changed while you were listening, and say nothing about what happened
before you started or while you weren't. Keep the push for routine use, and give
anything that can be wrong about money a pull that a person can trigger.
