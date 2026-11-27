# Chat key continuity: the server stopped being the last word on who reads a chat

Chat is end-to-end encrypted (`docs/chat-encryption.md`), and each message is
wrapped for every device of both people (`docs/chat-multi-device-keys.md`). The
list of those devices comes from the server. This document is about what that
meant (FF-SEC-018 in the November 2026 review), the trust-on-first-use check
that now stands between the server's list and the next message, the security
code two people can compare, and, in §8, the app half of FF-SEC-010: the hub
ticket that replaced the access token in the chat socket's URL.

It assumes both documents named above. `ChatKeyStore`, the device id, the v2
wrapped envelope, `decrypt` returning null and the outbox replay are all
load-bearing here and not explained again.

Line references are to the commit that introduced this document.

---

## 1. Encryption that asks the server whom to encrypt to

`WebCryptoChatCrypto.encrypt` wraps a message's content key for every device in
`ChatKeyStore.peerKeys(otherPartyId)`, and that map is whatever
`GET api/chat/keys/{otherPartyId}` last answered. The server can't read a
message. It can, though, decide who else can: add one row to `UserChatKeys` for
the other person, and every device that refetches the list wraps the next
message for that row's key too. Nothing on screen changes. The message is
delivered, both people read it, and a third party reads it as well.

Two ways that row gets there, from the finding:

- **Someone held the account for a while.** With a stolen token, `PUT
  api/chat/keys/me` with `DeviceId = "tablet"` publishes the attacker's key on
  the victim's account. A password reset revokes sessions; it doesn't touch
  chat keys. The trainer's app goes on wrapping for "tablet".
- **Someone controls the API or its database.** They don't need the account at
  all; they write the row.

`docs/chat-encryption.md` §8 named exactly this ("the server hands out the
public keys") and chose not to close it, on a threat model of database dumps
and subpoenas. The owner decided to close it now.

### Why nothing reported it

Nothing about it is incorrect code. A list from the server is parsed, every key
in it is imported, every wrap succeeds, every recipient decrypts. The tests
assert exactly that, and they should. "Encrypts to every device the server
lists" is the feature; that the list itself is a claim nobody checks is a
property of the design, and a test suite can only check the design it was
written against. The one signal the user could have used, a key they didn't
expect, was never shown to them.

---

## 2. Trust on first use, per partner

The rule is the one SSH and Signal use. The first time this account encrypts to
someone, it remembers their keys. After that, a key in the server's list that
it doesn't remember is a change, and **nothing is encrypted to that person
until the user accepts it.**

```
  peerKeys(bob)           the server's list (cached, see §4)
       │
  peerKeyChanged(bob)?    ChatKeyPins: every fingerprint pinned?
       │ no                     │ yes, a new one
       ▼                        ▼
  wrap and send           throw ChatKeyChangedException
                          → message stays pending in the outbox
                          → the thread shows the notice
                          → Accept: pin the new list, replay the outbox
```

What it is made of:

| Piece | Where | What it does |
|---|---|---|
| `ChatKeyFingerprint.of` | `domain/chat_key_continuity.dart` | SHA-256 of the key's `crv:x:y`, read from the parsed JWK so member order doesn't matter |
| `ChatKeyPins` | same file | `changed` (first contact pins silently) and `accept`, over the key vault |
| `ChatKeyStore.peerKeyChanged` / `acceptPeerKeys` / `securityCode` | `data/chat_key_store.dart` | the pins for the signed-in owner, from the devices `peerKeys` already holds |
| `ChatCrypto.peerKeyChanged` / `acceptPeerKey` / `securityCode` | `domain/chat_crypto.dart` | the boundary the repository and the fakes use |
| the check | `WebCryptoChatCrypto.encrypt` | after `peerKeys`, before any wrap |
| `ChatRepository.keyChanges` / `acceptPeerKey` | `data/chat_repository.dart` | a held send raises the notice; accepting replays the held rows |
| `ChatProvider.keyChangedFor` / `acceptKeyChange` | `presentation/providers/chat_provider.dart` | asked when a thread opens, and set by a held send |
| `ChatKeyChangeNotice`, `ChatSecurityCodeButton`, `ChatSecurityCodeDialog` | `presentation/widgets/chat_security_code.dart` | the notice, the header button, the code |

**What counts as a change.** A key in the list that isn't pinned. A key that
*left* the list is not one: the five-device cap evicts the least recently seen
device, and an evicted device that republishes the same key comes back without
a notice, because the pin was left as it was. Only accepting replaces the pin
with the current list.

**The check is in `encrypt`, not in the screen.** The screen asks too, when a
thread opens, so the notice is up before anyone types. But the screen is a
convenience; the send is the boundary. A replay after a reconnect, a retry, the
attachment path that finishes an upload and then sends: all of them go through
`encrypt`, and all of them are held. A check in the provider would have guarded
the one path a person was looking at.

**Receiving is not held.** `decrypt` still uses every key in the list,
accepted or not. Reading a message from a new device reveals nothing to anyone;
refusing to would turn a reinstall into a thread of "can't be decrypted"
bubbles, which is exactly the failure `docs/chat-encryption.md` §4 spent a
recovery path avoiding. "Messages already received keep decrypting" holds.

### Block, or warn and send

The task left the choice open. Blocking was chosen, and the cost is real.

Warning and sending anyway protects nobody: the message has gone to the new key
by the time the person reads the warning, and the attack only ever needed one
message. Blocking is the only version in which the notice can change what
happens.

The cost is friction on every legitimate change. A trainer on the web console
gets a new key whenever the browser's site data is cleared
(`docs/security-medium-findings.md` §7), and each client of theirs then sees the
notice the next time their phone refetches the trainer's keys. So the notice is
built to be cheap to clear: one sentence that says what usually causes it ("when
they reinstall or use a new device"), the held message shown as pending rather
than failed, and **Accept** on the notice itself, one tap, beside **Compare
codes**. A held message keeps its place: accepting replays the outbox in the
order it was written (`replayPending`), and a held attempt does not count toward
`maxReplayAttempts`, or three reconnects behind an unread notice would have
turned every waiting message `failed`.

The rejected middle ground was a timeout ("send anyway after a day"). It is
blocking for an attacker who can wait a day, which is all of them.

---

## 3. Where the pins live, and whose they are

```
chat_key_pins:<ownerId>:<partnerId>   JSON list of accepted fingerprints
```

In the key vault beside everything else in `docs/chat-encryption.md` §3, and
filed under the owner's id, which `ensureRegistered` records
(`chat_identity_owner`) before anything can be encrypted.

**Not cleared on an account switch.** `_forgetEverything` deletes the key pair,
the cached peers and the own-device list when a different account signs in. It
does not delete `chat_key_pins:`. The next account reads only entries under its
own id, so it never inherits anyone's pins, and the first account finds its
pins again when it signs back in. Clearing them would have made every sign-out
and sign-in on a shared device a first contact with everyone, and a first
contact is the one moment this design trusts the server unconditionally.

**Why by owner in the name and not one entry per device.** The background push
isolate never needs a pin (it only decrypts), so there was no reason to keep
the fixed-name trick the private key needs. Keying by owner is what lets two
accounts on one tablet each keep their own.

On upgrade, a device already holds cached peer lists and no pins. The first
`peerKeyChanged` for each partner pins the cached list, which is the list the
device has been encrypting to all along: the upgrade trusts nothing new.

---

## 4. When a device actually sees a new key

This part is easy to get wrong in the explanation, so it is spelled out.

`peerKeys` reads the peer's list from memory, then the vault, and fetches from
the server only when neither has it. The cached list is dropped by
`ChatCrypto.forget`, which `ChatRepository._decrypt` calls once per peer per
session after a message fails to decrypt. So a device sees a new key list:

- on first contact with that person, and
- after a message from them it can't read, typically one from their new device.

A key added to someone's account is therefore not used by a device until one of
those happens, and when it happens the check in §2 is in front of it. This
caching predates this change and isn't changed by it. It means the attack in §1
was already slower than "the next message", and it means the notice appears at
the moment the list is refetched, not at the moment the key was published.

---

## 5. The security code

`ChatKeyFingerprint.securityCode(myKeys, theirKeys)` is 60 digits in twelve
groups of five:

1. For each person, fingerprint every device key, de-duplicate, sort, and hash
   `forgeform-chat-code-v1|` plus the sorted fingerprints joined by `|`.
2. From that digest take six 40-bit chunks, each modulo 100 000, five digits
   each: thirty digits per person.
3. Sort the two halves and join them.

Step 3 is what makes it symmetric: both people compute the same two halves and
put them in the same order, whichever is "mine". The order of devices inside a
half doesn't matter because of the sort in step 1. The test pins one code
worked out independently in Python's `hashlib`, so a change to any step is a
visible break rather than two builds silently showing each other different
codes.

The chunks are built by multiplying, `value * 256 + byte`, never by shifting.
An `int` is 32 bits for a shift in a browser, which once stopped every web sync
(`docs/test-phone-findings-2026-10.md`); 2^40 is well inside the 53 bits a web
number holds exactly.

**What comparing it catches, and what it doesn't.** Each side's half is built
from what *that device* was told. If the server gives the trainer one list for
the client and the client another, the halves differ and the codes don't match:
the split view of a server in the middle is exactly what a code comparison
detects. A key that is genuinely in the database, such as the attacker's
"tablet" in §1, is in both people's view, so both codes include it and they
match. That case is the notice's job: it is what the trainer sees when their
device first meets the extra key. The code and the notice cover each other's
blind spot, which is why both were built.

"Mark as verified" was skipped (YAGNI): nothing in the app would read the flag,
and a verified state that a later key change has to clear is a second piece of
state to get wrong.

---

## 6. The screens

Both clients share the widgets, because both put the same column together:

| Surface | Notice | Security code |
|---|---|---|
| Trainee app (`CoachChatScreen`) | above the composer | app bar button |
| Console, desktop 3-pane (`MessagesScreen` `_ThreadPane`) | above the composer | context panel, **Security code** |
| Console, mobile (`_MobileThreadHeader`) | above the composer | header button |

The notice uses `StatusBadge.tintOf(warn)` for its wash and
`StatusBadge.foregroundOf(warn)` for its icon, with the words in `onSurface`, as
`RefreshFailedNotice` does: amber text on its own tint is short of 4.5:1. The
icon plus the sentence carry the meaning, never the colour. The whole notice is
one live region read as one sentence; both buttons are at least 44 px high. The
code is read to a screen reader as "Security code: 29885, 52116, ..." rather
than as twelve separate numbers. The German strings fit at 360 px, and the test
checks that neither button label wraps (`docs/text-wrap-check.md`).

The copy names the common cause first, because almost every change is benign
and a notice that reads like an alarm is one people learn to dismiss without
reading.

---

## 7. What is not done

- **This account's own devices are not pinned.** A key published on *your*
  account (the "tablet" in §1) is still among the devices your own phone wraps
  your messages for. The partner's pins stop their messages reaching it, and
  the code comparison doesn't (see §5). Closing it is the same check applied to
  `ownDeviceKeys` with its own notice ("a new device can read your chats"), and
  it belongs with the finding's server-side steps below, because without a way
  to *remove* a device, a notice can only say so.
- **The server-side steps of the finding.** Deleting other devices' chat keys
  on a password reset, and a Settings list of devices with a remove action, are
  API and settings work this change didn't take on. They are what makes the
  §1 "tablet" go away instead of merely being held.
- **Tests need `flutter pub run webcrypto:setup`.** The 39 chat crypto and key
  store failures on an untouched checkout are that step not having been run
  (`webcrypto` needs BoringSSL built for the host VM;
  `docs/chat-encryption.md` §7). CI runs it. With it, they pass. The pin and
  code logic is pure Dart over `package:crypto` precisely so its tests
  (`chat_key_continuity_test.dart`) run without it.

---

## 7a. What the review changed

An independent review of this work found one thing that misled users and three
that weakened the check, and named two gaps this section records.

**The code's promise.** The dialog first said that a matching code meant "your
messages reach only your devices and theirs". In the very attack this exists
for — a key really published on the partner's account, by someone holding a
stolen session — both people see that key, so the codes *match*, and the dialog
then offered "Accept new code". The careful path ended in pinning the attacker.
A matching code proves only that both of you see the same keys; it says nothing
about whose devices they are. The text now says that, and tells the user to ask
the partner whether they reinstalled or added a device before accepting
(`chatSecurityCodeBody`, both languages).

**One list, not two.** `encrypt` read the partner's keys for wrapping, then
asked separately whether they had changed. A `forgetPeer` between the two (the
server can cause one by sending a message the device can't decrypt) refetched
the list, so the check could pass on one list while another was wrapped.
`ChatKeyStore.peerKeysForSending` now reads the list once and answers both, and
`encrypt` wraps exactly what was checked
(`the keys checked are the keys wrapped: one read answers both`).

**Fail closed.** With no account recorded on the device, the check answered "no
change" and let the send through. Nothing reachable encrypted in that state, but
a check that can't be made must hold, not pass: the store now throws, the send
stays pending, and the screens (which ask through `ChatRepository`, which
already turns a failure into "can't tell") are unaffected
(`with no account on the device the check holds, never passes`).

**A code that differed for no reason.** The security code used the cached list,
refreshed only after a message failed to decrypt, so a partner who had added a
device saw a different code from yours with no notice on either side. Opening
the code view now reads the partner's list again when online; a new key found
that way is not accepted by being looked at — the notice appears and the next
send is held (`the security code view reads the partner's keys again`).

**Gaps that remain**, and are the open part of FF-SEC-018:

- *Clearing a browser's site data drops the pins too.* Pins live in
  `flutter_secure_storage`, which is `localStorage` on the web. A trainer who
  clears the console's site data loses their own key (which their clients then
  see change) and every pin with it, so the console re-trusts each client's
  current key list on first contact afterwards. Nothing warns about that.
- *The sender's own device list is not pinned* (§7). Every send also wraps for
  this account's other devices as the server lists them, so a key added to your
  own account reads what you send, with no notice. Closing that needs the
  server-side half of the finding — revoking other device keys on a password
  reset, and a Devices list the user can see and prune — plus a pin on one's own
  list.

## 8. The hub ticket (FF-SEC-010, the app half)

`docs/security-low-findings-data-chat-platform.md` §1 added `POST
api/Chat/hub-ticket`: a 60-second JWT that opens `/hubs/chat` and nothing else.
The API half was done; the app still sent its access token.

`SignalRHubChatClient._accessToken`, the factory the package calls at every
handshake, now asks `ChatApi.fetchHubTicket` for a fresh ticket in a browser.
The ticket request goes through the app's `ApiClient`, so an expired access
token is refreshed first and a session that has ended is refused locally, like
any other request (`docs/auth-session-expiry.md`), and it uses the shared HTTP
adapter rather than a new `Dio()` (`docs/mobile-data-usage.md` §10). A 404 means
an API older than the endpoint, and the factory falls back to the access token,
so a new app against an old API still connects. Any other failure throws, and
the package's start fails like a refused handshake: the transport backs off and
starts again as it already did. Nothing about the joins after a connect changed
(`docs/sync-architecture.md` part four).

**Only in a browser.** Reading `signalr_hub`'s transport settled it:
`web_socket_transport.dart` puts the token in `?access_token=` only under
`kIsWeb`; on a phone or desktop it sends `Authorization: Bearer`, and the
negotiate request is a header everywhere. A header is not in Cloud Run's
request log. Asking for a ticket on a phone would cost two extra requests per
connect (the factory runs for the negotiate and for the socket) to protect a
value that was never exposed. So `useHubTicket` defaults to `kIsWeb`, and a
phone sends its access token in the header as before. When the hub one day
stops accepting an access token in the query string, phones are unaffected.

Why the test suite had nothing to say: an access token in a URL works. The only
symptom is a line in a log the code never reads, and the only place the
difference between "URL" and "header" is decided is inside a dependency.

---

## The shape of it

Both halves of this are the same mistake seen from two sides: trusting a
channel for something it was never asked to guarantee. The key list was trusted
to be honest because it came from our own server; the socket URL was trusted to
be private because it travelled over TLS. Each was true for the property it was
built for (the list is *authentic* from the server, the URL is *encrypted* in
transit) and silently assumed for a property it doesn't have (the list is
*complete and nobody else's*, the URL is *never written down*).

> **Before relying on a value, name the party that could change it and the
> place it could be copied to. If either is someone other than the two people
> in the conversation, the check has to happen at the moment of use, on the
> device, where they can see it.**
