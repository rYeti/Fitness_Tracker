# Low and Info findings: data references, chat and platform

This document covers six findings of the November 2026 security review
(rYeti/Fitness_Tracker#189 Low, #190 Info): FF-SEC-010, 012, 019, 024, 028 and
029. The Medium findings are in `docs/security-medium-findings.md`, and this
follows its shape: what was wrong, why nothing reported it, what was decided,
and the shape of the mistake.

Line references are to the commit that introduced this document.

| § | Finding | What it took | Fixed by |
|---|---|---|---|
| 1 | FF-SEC-010 | read access to the request log | a one-minute hub ticket the app can put in the URL instead |
| 2 | FF-SEC-012 | another user's food or exercise id | refusing a reference to a row someone else owns |
| 3 | FF-SEC-019 | a socket left open after a relationship ended | evicting both sides' connections from the chat's group |
| 4 | FF-SEC-024 | a mistyped setting | refusing to boot without a signing key outside Development |
| 5 | FF-SEC-028 | a future cookie, or a host-based link | `AllowedHosts` set by a deploy variable; CORS fallback kept, on purpose |
| 6 | FF-SEC-029 | a network path to the database | `SSL Mode=Require` unless the connection string says otherwise |

The Low findings share a precondition that makes them easy to dismiss: each
needs something the attacker doesn't usually have, an id, a log, a socket held
open across a change. That is also why the code was written without them. Code
is written for the request in front of it, and every one of these is about a
value that outlives the request that made it: a token in a log line, an id in
a payload, a group membership on a socket, a default in the source.

---

## 1. A URL is a log line (FF-SEC-010)

A browser's WebSocket handshake can't carry an `Authorization` header, so
SignalR sends its token as `?access_token=` and `Program.cs` lifts it from
there for `/hubs/chat`. That is how every SignalR deployment works, and it is
correct. But Cloud Run's request log keeps the whole URL, query included, and
the token in it was the user's access token: an hour on every endpoint.
Anyone who can read the log, or a BigQuery export of it, can act as any user
who connected in the last hour.

### What changed

`POST api/Chat/hub-ticket` (`ChatController.MintHubTicket`) answers a
**hub ticket**: a JWT signed with the same key as an access token, naming the
same user, carrying one extra claim (`use: hub`), and expiring after
**60 seconds**. `HubTicket.MayBeUsedOn` is checked in the JWT bearer's
`OnTokenValidated` event (`Program.cs`): a ticket is refused on every path but
`/hubs/chat`, the minting endpoint included, so a ticket can't be exchanged
for a fresh one. A connection a ticket opened stays open after it expires,
exactly as one opened with an access token outlives that token; the token is
only checked at the handshake.

So a URL in the log now holds, at worst, one minute of "open a chat socket as
this user" rather than one hour of the whole API.

### What was decided, and what was rejected

**Signed, not stored and single-use.** The finding asks for a single-use
ticket. Single use needs a record of which tickets were spent, read and
written on every connect, and the instance that mints a ticket is generally
not the instance the socket lands on; they share no memory and there is no
backplane. That means a database row per connect and per automatic reconnect,
on a hub that went to some trouble to read nothing at connect
(`ChatHub.JoinTrainerGroup`'s remarks, `docs/sync-architecture.md` part four).
A 60-second lifetime gets most of the benefit: a replay has to happen within a
minute of the log line being written.

**A claim, not a second signing key or audience.** A different audience would
need a second JWT scheme and a policy on the hub. One claim and one check in
the existing event keeps every other endpoint exactly as it was. The check
reads the claim through `ClaimsPrincipalExtensions.IsHubTicket`, beside
`TryGetUserId`, because `Nothing_else_in_the_api_reads_a_callers_claims`
allows a claim read in that file only, and that rule is right.

**Access tokens still open the hub.** Every shipped app sends its access
token in that URL. Refusing it would end chat on every installed phone, so it
stays accepted.

### What remains

- **The app still sends the access token.** The fix takes effect when
  `SignalRHubChatClient._accessToken` (`lib/feature/chat/data/signalr_hub_chat_client.dart`)
  posts to `api/Chat/hub-ticket` and returns the ticket instead. The package
  calls that factory per connection and per reconnect, so a fresh ticket for
  each is automatic. That change is the app's, not this backend change's; the
  endpoint is ready for it. When a release with it has been the minimum for a
  while, the hub can stop accepting access tokens in the query string.
- **The reset link** (`reset-password-redirect`) was already moved to the
  fragment by FF-SEC-003 (`docs/security-medium-findings.md` §4). `?token=` is
  still read for links mailed before that, which live 15 minutes, so nothing is
  left to do there.
- **The log itself.** Restricting who holds Logs Viewer on the project, and
  whether a log sink or export exists, is an owner's check in the GCP console.

**Why nothing said anything.** A token in a query string works. The only
symptom is in a system the code never reads.

---

## 2. A reference is a claim about someone else's row (FF-SEC-012)

`POST api/Meal/{id}/foods/…` checked that the meal was the caller's and then
stored whatever `FoodItemId` it was sent. The workout exercise create and
update did the same with `ExerciseId`. Neither column has a foreign key, on
purpose: the device seeds built-in exercises locally, and a meal can outlive
its food (`docs/sync-dangling-references.md`). So nothing below the service
checked who owned the row at the other end, and a caller holding another
user's food or custom exercise id could put it in their own meal or workout,
see its content through their own reads and their trainer's console, and
have rows of theirs disappear when the owner deleted it.

### The check

- **Meals** (`MealRepository`): `AnyIsAnotherUsersFoodAsync` asks one query
  per call, single add and batch alike. The batch refuses the whole batch
  (`null`, so 404) inside its transaction, before anything is written,
  matching how it already refuses a deleted id: all or nothing.
- **Workout exercises** (`WorkoutRepository`): `IsAnotherUsersExerciseAsync`
  on create, and on update **only when the exercise changes**. The batch
  already answers per item (`requestedId`), so a refused item is left out of
  the answer and the others are stored.

Both refuse only **a row that exists and has another owner**. That is
narrower than "must be one of mine", and the difference is the whole design.

### Why so narrow

A sync write the API refuses never leaves the phone, and a dirty row the pull
skips holds back that row's future (`docs/mobile-data-usage.md`). So before
refusing anything, the question was what a legitimately syncing device or the
console ever sends:

| Reference | Who owns the row | Refused? |
|---|---|---|
| A built-in catalogue exercise | nobody (`UserId == null`) | no |
| A built-in seeded on the device and not on the server | no row | no |
| The user's own custom exercise or food | the caller | no |
| A trainer's exercise prescribed to the client | the client: the builder writes the client's *copy* (`docs/trainer-workout-builder.md`) under the client's id | no |
| A food or exercise id that was deleted, or never pushed | no row | no |
| Another user's food or custom exercise | someone else | **yes** |

`GetVisibleIdsAsync`, which the finding suggests, means "built-in or mine",
and a "must be visible" rule would refuse the second and fifth rows, which
real devices send. The trainer programme path can use it because it checks a
reference when the trainer *introduces* it in the console, where a refusal is
shown to a person; a sync push has nobody to show it to.

The update checks only a changed exercise for the same reason
`docs/trainer-programme-library.md` gives: a reference is checked when it is
introduced, not each time it is carried. A row stored before this check, or
one whose exercise changed hands, can still be reordered, and the usual update
costs no extra query.

404, not 403, as the rest of the API answers for someone else's row.

**Tests:** `ForeignReferenceTests` covers the refusal on each path (single,
batch, update, a create resolved to an update by its id) and that every
reference in the table above still saves.

**Why nothing said anything.** Every test that wrote a meal used the user's
own food; nobody writes a test from the point of view of a caller with
someone else's id. And "no foreign key" was a documented decision, which made
the missing ownership check look like part of it.

---

## 3. A group outlives the relationship it was joined under (FF-SEC-019)

A connection joins a conversation's group (`chat:{trainerId}:{clientId}`)
only while the pair is Active (`JoinClientGroup`, `JoinConversations`). But
nothing took it out again when the relationship ended, so a socket open
across a removal stayed in the group for the life of the socket, hours for a
console left open, and received whatever was broadcast to it.

### What is actually exposed

Less than it sounds. The group is named by the two **user** ids, and a send
into it (`SendMessageV2`) needs the pair to be Active at the moment it is
made, so after a removal nothing is sent into that group until the same two
people are Active again. That is the case the finding describes: a trainer
removes a client and re-invites the same account. The old connection then
receives the new thread's events. Message bodies are end-to-end encrypted
(`docs/chat-encryption.md`), so what leaks is metadata: ids, timestamps,
attachment ids.

### What changed

SignalR removes a connection from a group only by its connection id, and
keeps no list of a user's connections. So:

- `ChatConnections` (a singleton) records, per user, the connection ids this
  instance holds: added in `ChatHub.OnConnectedAsync`, removed in
  `OnDisconnectedAsync`. It is a dictionary under a lock; nothing is read from
  the database and nothing is joined. `Connecting_joins_no_group_and_reads_nothing`
  still holds.
- `LiveUpdateNotifier.ConversationEndedAsync(trainerId, clientId)` removes
  both users' connections from that pair's group. It never throws, because the
  relationship has already ended when it runs.
- It is called after every write that ends an Active relationship:
  - `TrainerClientController.Remove`, whichever side removes;
  - `JoinTrainer`, for the trainer a client leaves by joining another (one
    trainer per client), which the repository now reports as
    `ReplacedTrainerIds`;
  - `AuthService.DeleteAccountAsync`, for every relationship the account
    had, either side. The pairs are read **before** the delete, because the
    relationship rows go with the user.

Both sides are evicted, not only the removed party: the remaining side's
connection would otherwise also sit in a group for a relationship that no
longer exists, and receive the next one's traffic.

### Several instances

There is no backplane. `ChatConnections` knows only this instance's
connections, and `IHubContext.Groups` reaches only this instance's groups.
So a connection held by another instance is **not** evicted; it stays in that
instance's group until the socket closes. What keeps it from receiving
anything is the send rule above: nothing is sent into the group until the
pair is Active again. The remaining gap is therefore exactly "removed and
re-invited within the life of a socket held on another instance". Closing it
needs a backplane (Redis) or a check of the relationship on every delivery,
and neither is worth it for ciphertext metadata.

No app change was needed. The finding suggests a `RelationshipEnded` event
for the client to leave by itself, but eviction from the server's side needs
no client to cooperate, which also covers the clients already shipped.

**Why nothing said anything.** Every hub test joins and sends; none ends a
relationship in between. Group membership is state on a connection, and a
check made at join time is easy to mistake for a check that holds.

---

## 4. A default in the source is a published key (FF-SEC-024)

With `Attachments:Provider=local` and no `Attachments:Local:SigningKey`, the
local store signed its URLs with `local-dev-signing-key-not-for-production`.
Production uses R2, so this was a trap for a misconfiguration: a staging
deployment that picked the local store to save money would have handed out
URLs anyone could forge for any object.

`LocalDiskChatAttachmentStore.SigningKeyFor` now returns the configured key,
or in **Development** the old constant, and otherwise throws, so the API
refuses to boot. The E2E suite and local runs use the Development profile
(`launchSettings.json`), so nothing that uses the store today changes.

Generating a random key per process, the finding's other option, was
rejected: with more than one instance, or after a restart, a URL minted by
one process fails on another, and that fails as a broken image rather than as
a message anyone reads.

**Why nothing said anything.** A fallback that works is invisible; the
string's name was the only warning, and names aren't checked.

---

## 5. `AllowedHosts: *` and the any-origin CORS fallback (FF-SEC-028)

Both are safe today, for reasons the finding gives: auth is a bearer header,
not a cookie, so an any-origin response can't be read with a victim's
session; and the reset link reads `App:PublicBaseUrl` (committed in
`appsettings.json`), falling back to the request's `Host` only when that is
unset.

### What changed

`deploy.yml` passes a new, optional repository **variable**,
`API_ALLOWED_HOSTS`, as `AllowedHosts`. ASP.NET Core's host filtering then
answers **400** to a request whose `Host` isn't listed. Unset, nothing
changes (`*`).

It is a variable rather than a value in the workflow because a wrong list
answers every request 400, and the right list depends on what Cloud Run and
any custom domain present. Before setting it, the owner should:

1. List every host the API is reached at: the `run.app` address
   (`fittracker-api-soav3zyeaa-ey.a.run.app`), any custom domain, and any
   second `run.app` form Cloud Run shows for the service.
2. Separate them with **semicolons** (`a.run.app;api.forgeform.de`), never
   commas: `gcloud --set-env-vars` splits on commas, and host filtering takes
   semicolons.
3. Check after deploying that `curl -H "Host: evil.example" https://<api>/`
   answers 400 and the app still syncs. If it doesn't, unset the variable and
   redeploy; the previous revision keeps serving meanwhile.

### What was deliberately not changed

The finding suggests failing at boot when `Cors:AllowedOrigins` is empty.
`docs/cors-and-signalr.md` records the opposite as a decision: a missing
setting must degrade browser SignalR, not take the API down, because every
phone uses the API and none of them sends an `Origin`. Failing at boot would
take the mobile app down to protect a browser surface that, with bearer
tokens, has nothing to protect. The fallback is already credential-less (and
ASP.NET Core refuses to combine any-origin with credentials), `deploy.yml`
already warns when `WEB_ORIGIN` is unset, and the API logs a warning at
startup. That stays.

What would change the answer is the first cookie. If session cookies are ever
introduced, the any-origin fallback, `AllowedHosts: *` and
`WebSocketOptions.AllowedOrigins` (`docs/cors-and-signalr.md`, "What CORS does
not cover") all have to be revisited in the same change.

**Why nothing said anything.** Both settings are defaults, and a default
produces no diff to review.

---

## 6. `Prefer` is not encryption (FF-SEC-029)

The connection string is a secret (`DATABASE_URL`) the review couldn't see.
Npgsql's default is `SSL Mode=Prefer`: TLS if the server offers it,
plaintext if it doesn't, and nothing reports which. An attacker on the path
makes the server look as though it offers none.

### What the repository shows

`deploy.yml` passes the secret as `ConnectionStrings__DefaultConnection` and
attaches no Cloud SQL instance (no `--add-cloudsql-instances`) and no VPC
connector. So the API reaches its database over a network, by whatever host
the secret names, and nothing in the repository says whether that network is
private or what SSL mode the string carries.

### What changed

`DatabaseTls.Enforce` (called once in `Program.cs`, before `UseNpgsql`):

- **Development**, or a database on this machine (`localhost`, `127.0.0.1`,
  `::1`, or a Unix socket such as the Cloud SQL connector's `/cloudsql/…`):
  left alone. There is no network to listen on, and a local Postgres usually
  has no certificate.
- **The string names an SSL mode** (any spelling Npgsql accepts): left alone,
  as the owner's choice. If that choice is `Disable`, `Allow` or `Prefer`, the
  API logs a warning at startup.
- **Otherwise**: `SSL Mode=Require` is added.

The tests use SQLite and never reach this, and E2E runs in Development.

### The one risk, and what the owner must check

If the production database does **not** offer TLS, the new revision fails its
startup migration and never becomes ready. Cloud Run keeps routing to the
previous revision, so the failure is loud and nothing is served wrong; the
deploy log shows the Npgsql error. The way out is to write the mode the
database needs into the secret.

`Require` encrypts but, in Npgsql 8 and later, does not validate the server's
certificate, so it defeats passive capture and downgrade, not an active
impersonation. The owner should:

1. Read the `DATABASE_URL` secret (or `database-url` in Secret Manager) and
   note its host and any `SSL Mode`.
2. If the host is on the public internet, set
   `SSL Mode=VerifyFull` (with `Root Certificate=` if the provider's CA isn't
   in the container's store). Hosted Postgres providers document their CA.
3. After the next deploy, run from the API's connection (or the provider's
   console for that session):
   `SELECT ssl FROM pg_stat_ssl WHERE pid = pg_backend_pid();` must answer
   `true`.

**Why nothing said anything.** `Prefer` succeeds whether or not it encrypts.
A secure default and an insecure one look the same until someone sits on the
wire.

---

## 7. Two fixes that were each right, and wrong together (the merge)

This branch and the sign-in branch (`docs/security-low-findings-auth.md`) were
written side by side, and each was correct against the code it started from. Put
together, they broke each other in a way neither branch's tests could see.

**Both set `OnTokenValidated`.** The sign-in branch wired
`SessionVersions.ValidateAsync` there (FF-SEC-014); this one wired the hub-ticket
path check. An object initialiser can set a property once, so the merge had to
choose or combine, and keeping either alone would have compiled and passed every
test while silently dropping the other check. Both now live in one method,
`AccessTokenChecks.ValidateAsync`, which `Program.cs` wires and which the
`TestServer` in `SessionVersionTests` uses too. Before, that test server copied the
handler out of `Program.cs` by hand, so a wiring mistake in `Program.cs` could never
fail it.

**A ticket carried no session version.** `HubTicket.Mint` wrote `sub` and `use`
only. A missing `sv` reads as 0 — deliberately, so tokens issued before the claim
existed keep working — but anyone whose sessions had ever been ended (a password
change or reset, a confirmed email change) has a stored version above 0, so every
ticket they were given would have been refused. The ticket now copies the version
of the access token it was asked for with, which `OnTokenValidated` has just
confirmed is current. A ticket from before a later password change is refused at
the hub like any other token from before it.
`A_hub_ticket_opens_the_hub_only_and_carries_the_session_version` runs a ticket for
a user at version 1 through the real JWT handler: it opens `/hubs/chat/negotiate`,
is refused on `/me`, and is refused at the hub once the password changes again.

**A second code from your own trainer cut the chat.** `ReplacedTrainerIds` lists
every Active relationship a join revoked, including the one with the same trainer
when a client redeems a second code from them. The join answer then removed both
sides from that pair's chat group, although the new relationship is Active and the
chat carries on. `JoinTrainer` now leaves the joined trainer out
(`A_second_code_from_the_same_trainer_leaves_their_chat_group_alone`).

The independent review also noted a race it rated low and left as recorded in §3:
a `JoinConversations` that checked Active just before a removal can add a socket
after the removal took it out; the send rule (a send needs the pair Active) still
stands between that socket and anything new.

The lesson is about parallel work, not about tokens: two changes to one
cross-cutting hook (an event handler, a middleware slot, a claim both sides read)
need a test that exercises them *together*, through the real wiring. Each branch's
own tests proved its half and could not have proved the join.

## The shape, once more

Each of these is a value that outlived the context it was checked in:

- a token valid for an hour, copied into a log that lives for months (§1);
- an id checked for shape, never for owner (§2);
- a group membership checked at join, never again (§3);
- a key that was "for development" only by name (§4);
- defaults that are safe only while something else stays true (§5, §6).

The fix each time is the same move: check the value where it is *used*, for
as long as it is used, or make it not worth having once it escapes.
