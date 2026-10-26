# Chat crypto: a device id is a name anyone can claim

Two findings from a source-only security audit of the chat encryption, both
confirmed with a failing test before anything was changed, and both rooted in
the same assumption: that a value the envelope or the key directory *calls* a
device identifies one. It does not. A device id is a string that whoever
publishes a key picks for themselves, and the `"s"` field of an envelope is a
string that whoever builds the envelope writes in.

It assumes `docs/chat-encryption.md` and `docs/chat-multi-device-keys.md`. The
v2 wrapped envelope, the per-device ECDH derivation, the own-device cache and
`decrypt`'s null-on-failure contract are all load-bearing here, and none of
them is re-explained.

Nothing in this change alters the wire format. Every stored message and every
envelope a shipped build produces decrypts exactly as before; `decrypt` still
returns null rather than throwing; the server still gains no way to read a
body.

---

## 1. The secret cache trusted a name (L06)

`WebCryptoChatCrypto._shared` caches the AES key derived by ECDH between this
device's private key and another device's public key, because deriving is the
expensive step and a trainer console reuses it across a whole roster. It was
keyed by **device id**, on the reasoning `docs/chat-multi-device-keys.md` §11
spells out: a device's key pair does not change for the life of its id, so the
secret derived against it never goes stale.

That is true of an id this app minted for itself. It is not true of an id
somebody else published. `PUT api/chat/keys/me` lets an account publish under
any device id it likes — the unique index is `(UserId, DeviceId)`, so two
accounts may hold the same id — and this account's own device id is printed in
plain sight in the `"s"` field and the wrap map of every message it sends.

Trace it with a trainer, Alice (device `D1`), and two of her clients, Bob and
Carol:

1. Bob publishes a device under id `D1`, carrying **Bob's** public key.
2. Alice's console reads anything from Bob. The v1 path tries each of Bob's
   devices, derives `ECDH(Alice, Bob)` for "device `D1`", and caches it under
   `D1`.
3. Alice sends Carol a message. `_encryptV2` wraps the content key for every
   device of Carol's *and* every device of Alice's own, `D1` included. The
   self-wrap asks the cache for `D1` — and gets `ECDH(Alice, Bob)`.

Alice's own copy of her message to Carol is now sealed under a secret Bob can
derive from his own private key and Alice's public key. Whoever can see that
envelope with Bob's key in hand reads it: the operator of the server, a leaked
database plus Bob's cooperation. And Alice herself, on her next start, cannot
read what she sent, because a fresh instance derives the *real* self-secret and
the tag fails. The second half is what a user would notice; the first half is
what matters.

The legacy-sentinel bug §11 of the multi-device doc fixed was the same mistake
seen from the other side. `00000000-…` is a name every pre-migration row of
every account shares, so caching under it mixed peers up. The fix there
excluded that one id from the cache. The id was never the problem; keying a
cache on a name rather than on the input the cached value is a function of
was.

### The fix

The derived secret is a pure function of two things: this device's private
key and the other device's public key. So the cache is keyed by exactly that:
the other device's raw public key (`exportRawKey`, base64), and the whole map
is dropped whenever `ChatKeyStore.identityKey()` hands back a different private
key object (an account switch). With that key there is nothing for a name to
collide on, the legacy exception becomes unnecessary and is gone, and
`forget` has nothing to invalidate — a rotated key is a new entry.

`_encryptV2` also skips any peer "device" filed under one of this account's
own device ids. The envelope's wrap map has one slot per id, and the own-device
loop already overwrote that slot, so this changes no output; it says out loud
which party owns the slot instead of leaving it to loop order.

Rejected: the lead's suggestion of keying the *wrap map* by owner plus device.
Every shipped build looks up `w[myDeviceId]`; a new key shape is a new envelope
format that every installed app would read as unaddressed to it.

Rejected: refusing at the API to let two accounts publish the same device id.
A device id names an install, and an install can be shared — a trainer testing
a client account in the same browser profile is ordinary — so the collision is
legitimate data. The client must not trust the name either way.

## 2. Who sent this? The envelope never said (L13)

A v2 envelope carries `"s"`, the id of the device that sealed it. `_decryptV2`
looked that id up among this account's own devices first and the peer's
second, because a message from one of *my* other devices shows up in a thread
too. It never asked who the server said the message was from.

So Bob could take an envelope Alice sent him and send it back through the hub
as his own message. The hub attributes it to Bob — it is his connection. Alice
decrypts: `"s"` names her own device, which resolves among her own devices, and
her self-wrap is right there. The bubble shows her words, on his side of the
thread. With the content Bob already knows, that alone is little more than
quoting — but a check that accepts any attribution for any envelope also lets
whoever can write `ChatMessages.SenderId` (the threat `docs/chat-encryption.md`
§8 takes seriously: a database, not a live attacker) flip a message from one
side of a conversation to the other without the reader noticing.

### Why the compiler and the tests had nothing to say

`ChatCrypto.decrypt` took the conversation partner and nothing about the
sender, so there was nowhere to put the check. Every existing test decrypted a
message in the direction it was sent; a test that hands an envelope back the
way it came had never been written, because nobody had thought of the
direction as a property.

### The fix, without a new envelope

`decrypt` takes an optional `senderId`, the hub's attribution.
`ChatRepository._decrypt` passes `message.senderId`; the push decoder passes
the thread id, because a push only ever goes to the recipient. `_decryptV2`
then resolves `"s"` **only** among the devices of that party: the peer's when
`senderId == otherPartyId`, this account's own otherwise.

Why that binds without touching the format: the wrap for my device is sealed
under `ECDH(sealing device, my device)`. If `"s"` must resolve within Bob's
devices, unwrapping succeeds only when the wrap was made with a key that is
one of Bob's (or mine against one of Bob's — which my own sends never do,
since my self-wrap is `ECDH(me, me)`). Alice's own message carries no wrap for
her device under any key of Bob's, so the replay decrypts to null. Bob can
still send the same *words* in an envelope of his own — he can read them — but
that is him saying something, not him passing off Alice's message.

The conversation-list preview has no sender on the wire
(`ChatConversationDto` carries body, IV and version only), so it calls without
`senderId` and keeps the old either-party lookup. A preview is two lines of
grey text; the thread, which is what anyone acts on, is checked.

## 3. What is still not protected, precisely

Envelopes stay as they were, so these limits stay too. They are stated here
because the brief for this work asked what an old envelope lacks.

| Property | v1 (`ecdhP256AesGcm`) | v2 (`…Wrapped`), after this change |
| --- | --- | --- |
| Sender matches the hub's attribution | **No.** One symmetric secret per pair: either side's message is indistinguishable from the other's | Yes, in a thread and in a push. Not in the conversation-list preview |
| Message bound to its `messageId` | No | No — the server can swap bodies between two messages of one pair, or show one twice |
| Message bound to its conversation | No | Partly. A *peer's* message moved into another conversation fails (its sealing device is not that peer's). This account's *own* message moved from one of its conversations to another, still attributed to it, still reads |
| Server substituting public keys | Not protected (`docs/chat-encryption.md` §8) | Not protected. A server that hands out keys can also hand Bob's account a "device" carrying Alice's public key; nothing here detects that, and a safety number is still the answer |

Closing the remaining rows is additional authenticated data: AES-GCM's
`additionalData` over the sender id, the pair and the message id. That is a
**new envelope version**, and a v3 sent to a build that only knows v2 is a
message that build cannot read. It needs the same treatment v2 got for v1 — a
way to know every device of the peer can read v3 before sending it (a
capability published with the key, say), with v2 still sent otherwise and
both read forever. That is a product and rollout decision, not a bug fix, and
it is left to the owner. Section 2's caveat from `docs/chat-encryption.md` also
still applies: the preview has no message id, so its AAD would have to be
defined around that.

## 4. The rule it leaves

> **Key a cache by what its value is computed from, never by a name for it.**
> A derived secret is a function of two keys; an id that someone else chooses
> is not one of them.

> **A decryption that succeeds says the key was right, not that the story
> around it is.** Who the server says sent a message is a claim to check
> against the envelope, so it has to be passed to the code that can check it.

Tests that pin both: `test/chat/chat_crypto_test.dart`, group
`sender and device identity` — a peer publishing this device's id must not let
that peer unwrap this account's self-wrap (and the sender can still read it on
a fresh start), and an envelope handed back by the peer decrypts to null on
both sides. `chat_repository_test.dart`'s "history is decrypted before it
reaches the thread" checks the repository passes the hub's sender through.
