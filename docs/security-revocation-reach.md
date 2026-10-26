# Revocation reach: what "sign out everywhere" left signed in

A password reset is what someone does when they think a stranger is in their account. The
API answered it by revoking every refresh token, and the tests confirmed that the old
tokens no longer refresh. A security audit asked a different question: **after the reset,
can the stranger still read the account's messages?** The answer was yes, indefinitely,
and without ever holding a session again.

This document explains why, what changed on both sides of the API, how the owner's own
devices recover, and the rule it leaves behind. It builds on
`docs/security-profile-and-session.md` (the `sid` claim and the "a session is made in three
places" rule), `docs/chat-encryption.md`, `docs/chat-multi-device-keys.md`,
`docs/push-notifications.md` and `docs/auth-session-expiry.md`; none of those is
re-explained here. Line references are to the commit that introduces this document.

---

## 1. Two registrations that outlive a session

A device signed into an account leaves two things on the server besides its refresh token:

| Row | Written by | What it does once written |
| --- | --- | --- |
| `DeviceTokens` | `POST api/DeviceToken`, on every launch and sign-in | Every chat message to the account is pushed to that FCM token, ciphertext included |
| `UserChatKeys` | `PUT api/chat/keys/me`, from `ChatKeyStore.ensureRegistered` | Every message to or from the account wraps its content key for that device |

Neither row is tied to a session. Both are exactly what an intruder needs: the push token is
a delivery channel, and the chat key makes what arrives on it readable. So a stranger who
signed in once, on their own phone, kept receiving and decrypting every new message after
the owner reset the password. The phone did not need to refresh anything. It just had to
stay installed. The reset revoked refresh tokens (`AuthService.RevokeRefreshTokensAsync`, as
it was called) and touched nothing else. The same was true of a password change and of the
refresh endpoint's reuse detection, the other two places that end every session.

The phone side had the mirror image of the same gap. When a session ended by itself
(a reset elsewhere, an expiry), `TokenRefreshService` cleared the stored session and only
then announced it. `AuthNotifier.logout` then tried to unregister the push token, but the
`DELETE api/devicetoken/{token}` went out with no `Authorization` header and was refused.
The token stayed registered. Since the chat identity key deliberately survives sign-out
(`docs/chat-encryption.md` §3), the background push handler went on decrypting and showing
the account's messages on a phone that had been signed out, to whoever held it.

## 2. Why nothing noticed

Nothing here is wrong in a way a compiler checks. `RevokeRefreshTokensAsync` did what its
name says. The push and key tables were written by other features, at other times, each
correct on its own. The tests for the reset (`ConsentAndSecurityTests`) check that the old
refresh token stops working, and it does.

The missing question is the same one `docs/security-profile-and-session.md` found:
**revocation is a property of the whole account, and it fails at whatever you forgot to
list.** A test written against "the refresh token" passes. Nobody wrote one against "every
row that lets this account receive something". On the phone, the unregister test used a
client that always answered, so it never saw the one ordering where there is no credential
left to send.

| Defect | Compiler | Tests |
| --- | --- | --- |
| Reset leaves push tokens | Any `SaveChangesAsync` type-checks | Revocation tests only refreshed |
| Reset leaves chat keys | Same | Same |
| Surviving access token re-registers a push token | `[Authorize]` is satisfied by any valid token | No test registered after a reset |
| Expired session cannot unregister | A caught `DioException` is a valid outcome | The fake API never refused |
| Background handler shows when signed out | The handler takes no notion of "signed in" | Tests ran without a session and expected a notification |

## 3. What changed

### 3.1 Ending every session ends every registration (`AuthService.EndEverySessionAsync`)

The old `RevokeRefreshTokensAsync` is renamed `EndEverySessionAsync`, and in the same
`SaveChanges` that revokes the refresh tokens it removes every `DeviceTokens` row and every
`UserChatKeys` row of the user. All three callers (reset, password change, refresh-token
reuse) get it, because all three mean "nobody signed in before this point is still in".

The rows are deleted, not flagged. A flag would need every reader (the push sender, the key
lookup, the device cap) to learn to skip it, and a reader that forgot would be the same bug
again. Both tables already treat "no row" as a normal state: a user with no token simply
gets no push, and a device with no key row republishes it.

### 3.2 Registering a push token needs a live session (`DeviceTokenController.Register`)

Deleting the rows is not enough on its own. An access token stays valid for up to an hour
after its refresh token is revoked, and with it the intruder could simply call
`POST api/DeviceToken` again a second after the reset, getting the delivery channel back for
good. That is the "a still-valid credential mints a durable one" shape that
`docs/security-profile-and-session.md` closed for the profile endpoint, so the same tool
closes it here: the access token's `sid` must name an unrevoked, unexpired refresh token of
the caller (`IAuthService.IsSessionLiveAsync`, which shares its query with
`UpdateProfileAsync`). If not, the answer is `Challenge()`, a 401 with
`WWW-Authenticate: Bearer`.

That choice of answer matters for the owner's devices. The app's `ApiClient` answers any 401
in the foreground by refreshing and retrying once. A live session refreshes into a token
with a `sid` and the retry succeeds, so a token minted before the claim existed costs one
refresh and nothing else. An ended session cannot refresh, which is the point.

The chat-key publish (`PUT api/chat/keys/me`) was left as it is. A key is only useful with
a way to receive what is wrapped for it. Once the push token is gone and cannot come back,
the remaining way is the API itself, which needs an access token, and that ends within the
hour. Adding the check there too would buy nothing and would put a second endpoint on the
path every chat screen takes at startup.

### 3.3 A sign-out kills the token at FCM (`PushService.unregisterForCurrentUser`)

On the phone, the unregister still sends the DELETE first. Then, whether the DELETE worked or
not, it calls `FirebaseMessaging.deleteToken()`. A deleted token is dead at FCM. The server's
next send to it is rejected, and `PushNotificationService` already prunes tokens FCM
rejects. So the row is cleaned up even when no request could reach the server to remove it.

Ordering could not fix this. The brief for this change suggested "unregister before the
session is cleared", and that is what `logout` already does for a sign-out the user starts.
On the expiry path there is nothing left to order: `TokenRefreshService` learns the session
ended from a refused refresh, and at that moment no credential in the app is valid. Making
`DELETE api/devicetoken/{token}` anonymous (knowing the token as proof of owning it) was the
other option. It was rejected because it widens an API surface to fix a client-side
problem, and a phone that is offline at sign-out still would not reach it.

`deleteToken()` runs on every sign-out, not only on expiry. The DELETE can fail for want of
a network on an ordinary sign-out too, and the next sign-in mints and registers a fresh
token anyway, so there is nothing to keep. Because a new token can now appear while signed
out, the `onTokenRefresh` registration catches its own error instead of leaving an
unhandled one.

### 3.4 A signed-out device acts on no push (`handleBackgroundPush`, `handleForegroundPush`)

Both handlers now take `isSignedIn`, and `main.dart` passes `_hasStoredSession`: whether the
keystore holds an access token. It reads the keystore because the background isolate has
nothing else (the same reason the chat key lives there). An expired access token still
counts as signed in, because only a refused refresh clears it, so the normal case (a phone in
a pocket for a day, its token long expired) keeps showing notifications exactly as before.
A cleared session does not count. The foreground handler checks the same thing, so a phone
sitting on the login screen neither shows a chat nor starts a pull.

The identity private key is not touched. It survives sign-out on purpose, so the same person
signing back in can read their history. This check is what stops that key from being used
for anyone else in the meantime.

### 3.5 The device that changed the password puts its own back (`AuthNotifier.changePassword`)

A password change ends every session except the caller's, which gets a new pair. But the
caller's push token and chat key were deleted with everyone else's. The server cannot tell
which token row belongs to the caller, because a token row has never been tied to a session.
So after storing the new pair the app now calls `PushService.registerForCurrentUser()` and
`ChatKeyStore().ensureRegistered()`, without waiting for either.

## 4. The owner's devices, end to end

The hard constraint was that a reset must not cost the real owner their notifications or
their message history. This is how each of their devices comes back:

| Device | What happens | Push | Chat key |
| --- | --- | --- | --- |
| The one that changed the password | Keeps its session (new pair) | Re-registered at once (§3.5) | `ensureRegistered` finds no row for its device id and republishes the **same** public key under the **same** device id |
| Any other device, after a change or reset | Its next refresh is refused, `onAuthExpired`, `logout`: DELETE refused, FCM token deleted | Gone until sign-in; `login_screen` registers a new token | On sign-in, `HomeScreen` (or the console home) runs `ensureRegistered`; owner unchanged, key in the vault, so the same key is republished |
| A shipped build | Same as above, but without §3.3 to §3.5 | Re-registered on next launch or sign-in, as it always was | Republished on next `HomeScreen`/console start |

The history survives because `ensureRegistered` republishes, not regenerates. It only mints a
new key pair when the vault has none or a different account signs in
(`docs/chat-multi-device-keys.md` §6). Peers' cached copies of the owner's devices still
match, since the key never changed. A peer with no cache fetches the republished row. In the
short gap before the republish, a peer with no cache cannot encrypt to the owner. Its send
stays `pending` and is retried, the same as a message to someone who has not opened the app.

## 5. What it costs, and what stays open

**Shipped builds after a password change** lose push until their next launch, and their
chat key row until their next `HomeScreen` or console start, because only new builds
re-register at once. Peers who already have the key cached are unaffected in the meantime.

**A peer's warm cache still lists the removed device.** `ChatKeyStore` caches a peer's
devices in the vault and refreshes them only when a decrypt fails (`forgetPeer`). So after a
reset the owner's trainer keeps wrapping content keys for the intruder's device. This is
harmless only because §3.1 and §3.2 removed every way for that device to receive the
message. Telling peers that a device set shrank would need a signal on the chat protocol,
which is a separate change.

**An open SignalR connection outlives its token.** The hub is mapped without
`CloseOnAuthenticationExpiration`, so a connection opened with a valid access token stays
open after the token expires and keeps receiving the conversation's messages. Combined with
the warm cache above, an intruder who keeps a hub connection open across the reset still
reads new messages. Closing connections when their token expires means every console and
chat connection reconnects hourly, through `accessTokenFactory`, and that path needs its own
test before it is turned on. This is left for the owner (§6).

**The 60-minute access token window** is unchanged. Inside it the intruder can still call
the API, as `docs/security-profile-and-session.md` §4 already accepts. What changed is that
nothing they do in that hour lasts beyond it.

## 6. Left for the owner

- Whether to set `CloseOnAuthenticationExpiration` on the chat hub (§5), after testing that
  the console and the trainee chat reconnect with a refreshed token.
- Whether to add a "your devices" list (`GET`/`DELETE` of one's own push tokens and chat
  keys), so an owner can remove a device without resetting the password.
- Whether peers should be told when a device set shrinks, so a removed key stops being
  wrapped for at once rather than at the next decrypt failure.

## 7. The rule this leaves behind

> **Ending a session ends everything the session registered.** A row that lets an account
> *receive* something (a push token, a chat key, and any future webhook, mailbox or device
> registration) is part of the session, whether or not it has a foreign key to one. When a
> new table of that kind is added, `EndEverySessionAsync` must remove it, and the endpoint
> that writes it must require a live session (`IsSessionLiveAsync`), not just a valid access
> token.
>
> **On the device, "signed out" is checked where the data is used, not only where the
> session is cleared.** Anything that can run after a session ended (a push handler, a
> background task) asks whether one is stored before acting.

The general lesson is the same one as the profile endpoint's, seen from the other side.
That one asked: "what can still *mint* a session after it is revoked?" This one asks: "what
can still *deliver* to a session after it is revoked?" Both have to be answered by listing
every table and endpoint, because the code under test never fails. It only does less than
its name promises.

## 8. Verification

- `FitTracker.Api.Tests/RevocationReachTests.cs`: a password change, a reset and refresh-token
  reuse each remove every push token and chat key of the account and of no other; a wrong
  current password removes nothing; after a reset a chat message is pushed to no device; an
  access token that outlived a reset (and one with no `sid`) is answered with a challenge and
  registers nothing; a live session registers. Five of these failed before the change, in
  the way the audit predicted.
- `fittnes_tracker/test/push/push_service_test.dart`: a sign-out whose DELETE is refused with
  a 401 still deletes the token at FCM, and so does one with no token registered this run.
- `fittnes_tracker/test/push/push_messages_test.dart`: a signed-out device shows no chat in
  the background, and shows no chat and pulls nothing in the foreground. The existing cases
  run signed in and behave as before.
