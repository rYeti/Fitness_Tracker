# Six Low findings around sign-in: what each one let through, and why nothing said so

Six of the Low findings of the November 2026 security review (issue
rYeti/Fitness_Tracker#189): FF-SEC-011, 013, 014, 017, 020 and 022. The Medium
findings are in `docs/security-medium-findings.md`, the High ones in
`docs/security-rate-limits-and-dotnet10.md`.

A Low finding is one where the attack is hard to time, needs something that is
not public, or yields little. None of these was a way into an account by
itself. Each one is a place where the code did what it said for the caller it
was written for, and something else for a caller nobody had pictured: someone
with a stopwatch, a copied token, a second request, an old access token.

Line references are to the commit that introduces this document.

| § | Finding | What was possible | Fixed by |
|---|---|---|---|
| 1 | FF-SEC-011 | timing a login told you whether the username exists | the same password check for a name nobody has |
| 2 | FF-SEC-013 | deleting another user's push token | a delete scoped to the caller; a moved token is logged |
| 3 | FF-SEC-022 | two refreshes with one token both succeeding | a conditional update that one of them loses |
| 4 | FF-SEC-014 | an access token working for an hour after a reset or a deletion | a session version in the token, checked against the account |
| 5 | FF-SEC-020 | a date of birth changed to under 16; two accounts on one mailbox | the age rule on update; one spelling per address |
| 6 | FF-SEC-017 | none of the above leaving a trace | named log lines, an alert to set up, a runbook |

---

## 1. A stopwatch is an API (FF-SEC-011)

`LoginAsync` looked the username up and returned `null` when there was none.
For a name that exists it went on to `BCrypt.Verify`, which is slow on purpose:
about a hundred milliseconds at the work factor the hashes are made with. Both
paths answer `401 Invalid username or password.`, word for word. The answer was
identical and the time to give it differed by two orders of magnitude, so a
script that times ten thousand common usernames and keeps the slow ones has a
list of accounts.

Nothing could have reported it. The return type is the same, the status is the
same, and a test that asserts "an unknown user gets 401" passes. Time is not in
any signature.

The fix (`AuthService.cs:57-71`) verifies the typed password against
`UnknownUserHash` when the user is missing: a hash of 32 random bytes, made
once per process with the same `HashPassword` call real passwords go through,
so it carries the same work factor without anyone writing that number down a
second time. It matches nothing anyone will type, and the result is thrown
away. Hashing a constant such as `"x"` would have worked too; random bytes cost
nothing more and leave no fixed string to wonder about.

The test (`AuthLowFindingsTests.An_unknown_username_costs_a_password_check_like_a_known_one`)
takes the fastest of three logins for a known and an unknown name and requires
the unknown one to take at least half as long. The fastest of three matters: a
busy CI machine can only make a run slower, so the minimum is the honest cost,
and a threshold of half is far from both the broken value (a hundredth) and the
fixed one (about equal).

**Not done.** Registration still refuses a taken email, and so still confirms
that an address has an account, where forgot-password is careful not to. The
fix is to answer "check your inbox" either way, which needs email verification
at registration, and that does not exist. It is the same enumeration at a lower
rate (five registrations a minute per address, with a consent tick and a date
of birth each).

**The shape:** two paths with the same answer are only the same to someone who
cannot measure them.

---

## 2. Knowing a token is not owning the device (FF-SEC-013)

`DELETE api/DeviceToken/{token}` removed the row for that FCM token whoever it
belonged to. This was a decision, and the comment defended it: the app calls it
while signing out, the point is that the token stops belonging to anyone, and
"knowing the token is proof enough of possession of the device".

The reasoning fails at its last step. A registration token is not secret the
way a password is. It shows up in logcat, in backups, in a crash report. Anyone
signed in who has seen one could stop that phone's chat notifications.

The comment's real worry, a token left behind delivering the last user's
messages to the next one, is met without the hole. `PushService.unregisterForCurrentUser`
is documented to run **before** the session is cleared, so the delete arrives
with the owner's own access token. Scoping it to the caller
(`DeviceTokenRepository.DeleteAsync(userId, token)`, `DeviceTokenRepository.cs:52`)
changes nothing for the app. Someone else's token answers 204, exactly like a
token that was never registered, so the answer does not say whether a token
exists.

The second half of the finding, that `POST` moves an existing token to the
caller, stays, because it is the feature: one phone, two accounts, and the
token must follow whoever signed in last. The server cannot tell that from
someone registering a copied token, because nothing in a token proves which
device sent it. So the move is logged (`push.token_moved from {FromUserId} to
{UserId}`, never the token), which makes the abuse visible instead of
impossible. What the taker gets is ciphertext and a sender's display name; the
key to read it never leaves the victim's phone (`docs/chat-encryption.md`).

The logger is an optional constructor parameter so the fifteen tests that build
the repository by hand did not have to change; the container supplies it.

**The shape:** "whoever knows this value may act on it" is only safe for values
that are kept like secrets. Before relying on it, ask where else the value is
written down.

---

## 3. A read is not a claim (FF-SEC-022)

Refresh tokens rotate: redeeming one revokes it and issues the next, and a
revoked token presented again is treated as theft, which ends every session of
that user. That detection depends on the second use *seeing* the first.

`RefreshAsync` read the token, checked `RevokedAt == null` in memory, issued a
new pair, and only then wrote `RevokedAt`. Two requests arriving together both
read the row before either wrote it. Both passed the check, both got a pair,
and detection never fired, because neither request ever saw a revoked token.
For a thief who can fire at the moment the app refreshes, that is a second
chain nobody knows about.

### 3a. The fix

The token is now spent by an update that states what it expects to find
(`AuthService.cs:478-503`):

```csharp
var claimed = await _db.RefreshTokens
    .Where(t => t.Id == existing.Id && t.RevokedAt == null)
    .ExecuteUpdateAsync(set => set.SetProperty(t => t.RevokedAt, now));
if (claimed == 0) { /* someone else spent it: reuse */ }
```

This is one SQL statement, `UPDATE … WHERE "Id" = … AND "RevokedAt" IS NULL`,
and the database decides who wins. On Postgres at its default isolation level
(read committed) the second `UPDATE` waits for the row lock the first one
holds; when the first commits, the second re-checks its `WHERE` against the new
row, finds `RevokedAt` set, and changes nothing. The loser sees `0` and goes
down the reuse path: every session of the user ends, the winner's new pair
included. That is deliberate. The server cannot tell which of the two was the
owner, and it is what already happened when the same two requests arrived a
second apart.

Claim and issue run in one transaction. Without it, a failure between the two
(the insert of the new token failing) would leave the old token spent and
nothing in its place, and the app's retry would then present a revoked token
and trip reuse detection: a transient database error turned into a sign-out on
every device. With it, a failed issue rolls the claim back.

The rejected alternative was a concurrency token on `RevokedAt` and catching
`DbUpdateConcurrencyException`. It gives the same guarantee, but it changes how
every other write to the table behaves (logout and the revoke-all path would
start throwing on a row that changed under them) to protect one call site.

### 3b. What SQLite can and cannot prove

The tests run on SQLite, in memory, on one connection. There is no second
connection to race with, so SQLite cannot show two requests overlapping, and it
has no row locks to show waiting on.

What it can show is the logic. `A_refresh_that_loses_the_race…` uses the
house's `InterleavedCommit`: it runs `UPDATE "RefreshTokens" SET "RevokedAt" …`
on the request's own connection just before the request's first write, which is
exactly the state the loser meets: read as unspent, spent by the time it
writes. Against the old code the first write was the insert of the new token,
and the request returned a pair. Against the new code the first write is the
conditional update, which changes nothing, and the request returns `null` with
nothing live left.

What that leaves unproven is the part that is Postgres's: that a blocked
`UPDATE` re-evaluates its predicate after the lock is released. That is
documented behaviour, and it was checked once by hand while writing this: eight
tasks, each with its own Npgsql connection, redeemed one token at the same
instant against a local Postgres 16, twenty rounds. Every round had exactly one
winner, two token rows and none live. That run is not in the suite (the suite
has no Postgres), so it is evidence, not a regression test.

**The shape:** a check made on a value you read is a statement about the past.
If the decision must hold when you write, put the condition in the write. The
sync code has the same rule for deletes (`docs/sync-architecture.md`: a guard
is repeated in the delete's own predicate).

---

## 4. A token that outlives its reason (FF-SEC-014)

An access token is a signed statement: this is user X, until this time. The API
checked the signature and the time and never asked the database anything, which
is what makes a JWT cheap. It also means nothing could end one early. A
password reset revoked the refresh tokens, so no *new* access token could be
had, and the old one went on working for the rest of its hour
(`Jwt__AccessTokenMinutes=60`). So did the token of an account that had been
deleted.

A reset is often "someone else is in my account". Sixty minutes is long enough
to export everything.

### 4a. The options

| Option | Cost per request | Ends a token | Problem |
|---|---|---|---|
| Shorten the token to 10 to 15 minutes | none | within 15 minutes | four to six times the refreshes; the background sync, which may not refresh, would only ever work within 15 minutes of the app being open (`docs/auth-session-expiry.md` §5); a deleted account still works for 15 minutes |
| An in-memory "revoked since" list | none | at once | per instance: Cloud Run runs several and there is no backplane, so the other instances never hear |
| Look the user up on every request | one query | at once | a database read on every request, for an event that happens a few times a year per user |
| **A version in the token, compared with a briefly cached copy** | one query per user per 30 s per instance | at once on the instance that ended it, within 30 s on the others | the 30 s |

The last is what was built. It is the only one that is correct across instances
without paying for it on every request.

### 4b. How it works

`Users.SessionVersion` is an integer that starts at 0. `GenerateJwtToken` writes
it into the token as the claim `sv`. `SessionVersions.ValidateAsync`
(`Services/SessionVersions.cs`), wired as `JwtBearerEvents.OnTokenValidated` in
`Program.cs`, runs after the signature and lifetime have passed, and compares
the token's number with the account's. If they differ, or the account is gone,
it calls `context.Fail(…)`.

The account's number comes from `IMemoryCache`, read from the database when the
instance has no copy, and kept for `SessionVersions.CacheFor` (30 seconds). So
an active user costs one single-column primary-key read per half minute per
instance, whatever number of requests they send;
`An_instance_that_did_not_end_the_session…` asserts the second check issues no
query.

The number moves in `RevokeRefreshTokensAsync`, which was already the one place
that means "end every session of this user", called from the password reset,
the password change, the confirmed email change, and reuse detection. It is
incremented on the tracked `User` and saved in the same `SaveChanges` as the
revocations, so there is no moment where one happened and the other did not.
The instance that did it writes the new number into its own cache at once
(`SessionVersions.Remember`); account deletion writes "gone".

Three decisions are not obvious from the diff.

**The tracked entity, not a bulk update.** `ChangePasswordAsync` ends every
session and then issues the caller a fresh pair, so that this device stays
signed in. That pair must carry the *new* version. Incrementing with
`ExecuteUpdate` would have left the `User` object in memory at the old number,
and the token issued a line later would have been dead on arrival. `FindAsync`
returns the instance the context already tracks, so the increment and the token
read the same object. `A_password_change_ends_the_other_tokens_and_the_pair_it_answers_with_works`
pins it.

**A missing claim reads as 0.** Tokens issued before this deploy have no `sv`.
`ClaimsPrincipalExtensions.SessionVersion()` reads that as 0, which is what
every account starts at, so the deploy signs nobody out and a shipped app
notices nothing until a session is actually ended. (The claim is read there,
beside `TryGetUserId`, because that file is the one place allowed to read a
caller's claims; `Nothing_else_in_the_api_reads_a_callers_claims` enforces it.)

**The refusal is a challenge.** `context.Fail` makes the JWT handler answer 401
with `WWW-Authenticate: Bearer error="invalid_token"`. That header, not the
status, is what the app reads as "this session is over"
(`docs/auth-session-expiry.md` §4.2): it tries its refresh token, which the
same event revoked, and goes to the login screen. A bare 401 from a controller
would have left the app retrying. The tests assert the header, through a real
`TestServer` and the real handler.

### 4c. What it does not do

- **Up to 30 seconds on other instances.** Lowering `CacheFor` trades database
  reads for that window. A shared cache would close it and is not worth a new
  moving part for a Low finding. The window is one-sided on purpose: it lets an
  *old* token live a little longer, never refuses a *new* one. The first version
  compared for equality with the cached copy, so the user's own pair from a
  password change, carrying n+1, was refused for up to 30 s by every instance
  still holding n — the device that had just changed its password failed its
  next requests, and the background isolate latched on the challenge. A token
  can only carry a number the database once held, so a number above the cached
  copy means the copy is stale: the instance reads again, remembers the answer,
  and compares with that (`The_new_pair_is_accepted_at_once_by_an_instance_that_did_not_end_the_session`).
  The review that found this also noted the single-instance version of the same
  race (a cache miss that read before the bump overwriting `Remember`'s newer
  value); the re-read heals that too.
- **An open SignalR connection stays open.** The token is checked when the
  socket connects. A console that is connected during a reset keeps its
  connection until it drops; it cannot reconnect or call the API.
- **Sign-out of one device** revokes that device's refresh token and does not
  move the version, because that would sign out the others. Its access token
  runs out on its own.
- **A narrow race on the device that changes the password.** A request of that
  same device, in flight while change-password commits, is now refused. If the
  app refreshes before it has stored the new pair, it presents the old refresh
  token, which trips reuse detection and signs the device out. The window is
  the few milliseconds between the server's commit and the app storing the
  answer.
- **Two session-ending events at the same instant** can both move the version
  from n to n+1. Every token issued before either is still refused.

**The shape:** a credential that states a fact ("this is user X") is only as
current as the last time someone checked the fact. Decide how stale it may be,
and write that number down; here it is 30 seconds, where it had been 60 minutes
by accident.

---

## 5. A rule enforced where it was first needed (FF-SEC-020)

Three things were in this finding. One was already fixed.

### 5a. The age rule on update

Registration refuses a date of birth under 16 (`MinimumAge`,
`docs/legal-compliance-eu-de.md` §19.1). `UpdateProfileAsync` wrote whatever
date it was sent. Register as an adult, then correct the date: the API stored
it. The rule lived at the door it was written for, and the profile had its own
door.

`UpdateProfileAsync` now throws `TooYoungException` when the date is under the
minimum age, and the controller answers `400 too_young`, the code the app
already words in the user's language for registration.

It applies **only when the date changes**. The profile screen sends the whole
profile back, date included, to change a name. An account created before the
rule existed, with a date under 16, would otherwise be unable to edit anything.
Refusing an unchanged date writes nothing new and protects nothing; what to do
about such accounts is a legal question (`docs/legal-compliance-eu-de.md` §11),
not something a name change should decide.
`An_account_from_before_the_age_rule_can_still_edit_its_name` pins that.

### 5b. A taken email as a 500: already fixed

When the finding was written, `UpdateProfileAsync` wrote the email, and a taken
one hit the unique index and surfaced as an unhandled `DbUpdateException`. Since
FF-SEC-005 the profile cannot change the address at all
(`AuthService.cs:169`: a different address throws
`EmailChangeNeedsConfirmationException`, 400). The change goes through
`email-change`, which answers `409 email_taken` up front (`AuthService.cs:225`),
and the confirmation catches the index for the race between check and save
(`AuthService.cs:285-297`). Nothing was changed for this part.

### 5c. One mailbox, two accounts

Postgres compares text exactly, so the unique index on `Users.Email` saw
`Anna@x.de` and `anna@x.de` as two addresses, and so did the lookup. Two
accounts could share a mailbox, and forgot-password found an account only when
the address was typed in the spelling it was registered with.

Two changes, because there are two kinds of rows:

- **New addresses are stored trimmed and lower-case** (`NormalizeEmail`, at
  registration and at an email-change request). From now on the existing unique
  index enforces "one account per mailbox" by itself, including against two
  registrations racing each other.
- **The lookup compares lower-case to lower-case**
  (`UserRepository.GetUserByEmailAsync`), so it finds an older mixed-case row
  however the address is typed.

And a migration (`20261112110000_LowerCaseEmails`) lowers the rows that are
already there. The finding's own note, "check for collisions first", is the
important part. If two accounts already differ only in case, lowering both
violates the unique index, the migration fails, and because the API migrates at
startup, **the API does not start**. A data fix that can take production down
on data nobody has looked at is not a fix. So the migration lowers a row only
when no other row would collide with it, and leaves colliding rows exactly as
they are. It was run against a local Postgres 16 holding `Anna@X.de`,
`anna@x.de`, `ANNA@x.de` and `Bob@Y.de`: the three Annas were left alone, Bob
became `bob@y.de`, and the migration succeeded.

Colliding accounts, if there are any, are for the owner to resolve by hand
(they are two people's data, or one person's twice). This lists them:

```sql
SELECT lower("Email"), count(*), array_agg("UserName")
FROM "Users" GROUP BY lower("Email") HAVING count(*) > 1;
```

Until then the lookup returns the oldest of them, so forgot-password goes to
one account deterministically, and neither spelling can be registered again.

Rejected: a unique index on `lower("Email")` (it cannot be created while
collisions exist, with the same startup failure) and `citext` (an extension and
a column-type change for the same result). The cost of the choice made is in a
`shortcut:` comment: `lower("Email")` cannot use the plain index, so
registration, a reset request and an email change each scan `Users`. That is
three rare operations on a small table; an expression index is the upgrade when
it is not small.

`SQLite`'s `lower()` only folds ASCII; the tests use ASCII addresses.
Usernames are still case-sensitive: that was not in the finding, and changing
what a user types to sign in is not a quiet change.

**The shape:** a rule checked in the handler that first needed it is a rule
about that handler. Every other write to the same column is a door without it,
and the compiler does not know the column has a rule.

---

## 6. Detection nobody could see (FF-SEC-017)

The code that notices an attack existed: reuse detection revokes a chain, a
wrong password is refused. None of it left a line anywhere. A replayed refresh
token would sign a user out everywhere, and the only evidence would be the user
wondering why.

`AuthService` now logs each event (the comment block at `AuthService.cs:51`):

| Line starts with | Level | When |
|---|---|---|
| `auth.login_failed` | Warning | wrong password (with the account id), or an unknown username (without) |
| `auth.password_check_failed` | Warning | wrong current password on a password change, an email change or an account deletion |
| `auth.refresh_reuse` | Warning | a spent refresh token presented again, or two at once (§3) |
| `auth.password_reset_requested` / `auth.password_reset` | Information | a reset link sent to an existing account / redeemed |
| `auth.password_changed` | Information | |
| `auth.email_change_requested` / `auth.email_changed` | Information | |
| `auth.account_deleted` | Information | |
| `push.token_moved` | Information | a device token registered by another account (§2) |

**What is in a line, and what is not.** The account's id, and nothing else
about the person. Never a password, a token or a link. Not the email address:
it is personal data, the id already identifies the account to anyone entitled
to look it up, and logs are kept, exported and read under looser rules than the
database (Art. 5(1)(c) GDPR, data minimisation). And not the username that
failed to match. That one is tempting, because it is what you would search for
during credential stuffing, but a mistyped login is often an email address, and
now and then a password typed into the wrong field. The address the request
came from is already in Cloud Run's request log beside the line.

The test (`Every_security_event_is_logged_by_name_with_the_account_id_and_nothing_secret`)
drives every event once, compares the exact lines, and then asserts that no
line contains any password, token, username or address used in the run. The
second assertion is the one that keeps the rule: a later edit that adds
`{Email}` to a message fails it.

The event name is the first word of the message, not an `EventId`, because
Cloud Run's console logger writes text, and a text filter on a fixed prefix is
what a log-based metric can use today.

### 6a. For the owner: the alert

Code cannot create this; it is two commands in the project that hosts the API.

```bash
gcloud logging metrics create auth_login_failed \
  --description="Failed sign-ins" \
  --log-filter='resource.type="cloud_run_revision" AND textPayload:"auth.login_failed"'

gcloud logging metrics create auth_refresh_reuse \
  --description="A refresh token was presented twice" \
  --log-filter='resource.type="cloud_run_revision" AND textPayload:"auth.refresh_reuse"'
```

Then, in Monitoring, two alert policies to an email channel: `auth_login_failed`
above 50 in 5 minutes (a start; tune it to normal traffic), and
`auth_refresh_reuse` above 0. Expect the second to fire occasionally without an
attack: two isolates of one phone refreshing together look the same
(`docs/auth-session-expiry.md` §2.2). One a week is noise; one account
repeatedly, or many accounts in an hour, is not.

### 6b. Breach runbook

`docs/legal-compliance-eu-de.md` §10 asks for this half page. It is a draft for
the owner to correct, and the legal facts in it (deadlines, who is notified)
are that document's, with its sources.

1. **Notice.** An alert above, a user report, or a provider's notice (Google
   Cloud, Cloudflare, Stripe, RevenueCat). Write down the time: the 72 hours of
   Art. 33 run from when the operator *became aware*.
2. **Contain, the same hour.** A stolen session: reset that user's password
   (ends every session and token, §4). A leaked signing key or secret: rotate
   it (`docs/security-medium-findings.md` §6b); a new JWT key signs everyone
   out within the hour. A hole in the code: take the endpoint down before
   fixing it.
3. **Establish what was reached.** Which accounts (by id, from the `auth.*`
   lines and the request log), which data (health data: weight, measurements,
   nutrition, photos; chat is end-to-end encrypted and progress photos are
   not), and from when to when.
4. **Decide on notification.** A risk to people's rights: report to the
   supervisory authority within 72 hours, even with incomplete facts (a first
   report can be completed later). A high risk, which health data usually is:
   also tell the affected users, in plain words, what happened and what they
   should do.
5. **Record it** either way (Art. 33(5)): what happened, what was affected,
   what was done, and why it was or was not reported. A dated file in the
   repository's private notes is enough.
6. **Afterwards.** Fix the cause, add the test that would have caught it, and
   write the section in `docs/`.

**The shape:** a control that acts without recording that it acted protects the
one user it fired for, once. The record is what turns it into knowing.

---

## 7. The pattern

| Finding | The code was right about | And silent about |
|---|---|---|
| FF-SEC-011 | what a failed login answers | how long it takes to answer |
| FF-SEC-013 | a device signing itself out | who else knows the token |
| FF-SEC-022 | one refresh | two |
| FF-SEC-014 | who the token names | whether that is still true |
| FF-SEC-020 | registration | the other write to the same columns |
| FF-SEC-017 | stopping the attack | telling anyone |

In each case the function did what its name says, and its tests said so. What
was missing was never inside the function: it was a second caller, a second
request, a later moment, a reader of the logs. A type checker reasons about one
call, and a unit test usually about one caller. The questions that find these
are about everything else: who else can call this, what if it is called twice
at once, what was true when this value was made, and who would know.

## 8. Verification

`FitTracker.Api.Tests`: `AuthLowFindingsTests` (11), `SessionVersionTests` (6),
`DeviceTokenTests.Unregistering_someone_elses_token…` (1). The suite went from
870 to 888 tests, all passing. `dotnet ef migrations has-pending-model-changes`
reports none, and both migrations were applied to a local Postgres 16 from the
previous migration.

Not verified here: the app's behaviour on a `too_young` answer to a profile
save, and on the challenge a request receives right after a password change
(§4c); the alert (§6a), which needs the Google Cloud project.
