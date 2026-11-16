# Attachments the server cannot open: what an encrypted file costs

> **Note (2026-11-16):** `chat-attachments.spec.ts` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

Chat could only carry text. This is the write path, the storage, and the
rendering for photos, videos, voice notes, audio files and documents — and
the handful of decisions that are not obvious from reading the diff.

It assumes `docs/chat-architecture.md` and `docs/chat-encryption.md`. The
outbox, the client-generated `messageId`, the ack, the ECDH key exchange and
`ChatCrypto`'s null-on-failure contract are all load-bearing here, and none
of them is re-explained.

Line references are to the commits on `claude/chat-media-attachments-8dpi45`
that introduced this feature.

---

## 1. The read path was built and had never run

`MediaType`, `Url` and `ThumbnailUrl` had been on `ChatMessage`,
`ChatMessageDto`, the Dart `ChatMessage` and `ThreadMessage` since the first
chat migration in August — propagating faithfully through four layers and
carrying `null` on every message that had ever been sent. There was no
upload endpoint, no storage, and no upload path anywhere in the repository.

> **Plumbing that has never had a value flow through it is not half-done, it
> is untested — and the compiler is happy about a column nothing writes.**
> Every layer type-checked. Nothing in the toolchain distinguishes a field
> that is faithfully threaded through from one that is faithfully threaded
> through and empty.

The consequence that mattered for this feature: those three columns could
not simply start being written. A build already in the wild reads
`MediaType.values[media]` by ordinal (`chat_message.dart`), and the moment
the server writes a value that index has never seen, that build throws —
see §2.

---

## 2. The enum index that could take down a thread

`MediaType.values[media]` is a live crash landmine the instant the server
writes a value the client doesn't recognise. `MediaType.values` had length 2
in every shipped build before this feature; an index of 2, 3 or 4 throws
`RangeError` inside `ChatMessage.fromJson`, called from `ChatRepository`'s
history loop and from the SignalR receive handler. A voice note sent to a
trainee on an older build would not degrade — it would throw out of the
loop, and the whole thread would render `"Could not load this
conversation."` forever, on every future load, not just the one message.

The fix was not "guard the lookup and carry on writing the column." It was
**the server never writes `MediaType`, `Url` or `ThumbnailUrl` on
`ChatMessage` at all.** Every attachment descriptor lives entirely inside
the encrypted manifest (`ChatBodyCodec`, §3), where an old client sees only
an unfamiliar body string — the same "renders as plain text" fallback every
future protocol change gets for free, because the manifest starts with a
human-readable `note` (§3).

The three columns are still on the model, still plumbed, still never
written. Both enums still gained the new values — nominal on the C# side
(`FitTracker.Api/Enums/Media.cs`), the manifest's own `kind` vocabulary on
the Dart side — but the Dart lookup that decodes a manifest's `kind`
(`ChatAttachmentRef.tryFromJson`) is bounds-checked and falls back to
`document` on an index it doesn't recognise, because *that* field really is
sent for real, by a future client, to a build that predates it:

```dart
final kind = kindIndex != null && kindIndex >= 0 && kindIndex < MediaType.values.length
    ? MediaType.values[kindIndex]
    : MediaType.document;
```

> **A wire format that deserialises by ordinal is a contract with every
> build in the wild.** The fix generalises: never write a plaintext ordinal
> column a shipped client indexes into, and guard every ordinal lookup that
> a genuinely new value can still reach.

This has a side benefit nobody asked for: the `ChatMessage` row no longer
records whether an attachment is a photo or a voice note. Compatibility
forced a small privacy win.

---

## 3. Why the key travels in the message, not the bucket

Each attachment is sealed under its own fresh, random AES-256-GCM key —
independent of the ECDH conversation key `ChatCrypto` derives — and that key
travels *inside* the same encrypted envelope the message body already goes
through:

```json
{ "note": "Photo — update ForgeForm to view attachments",
  "ff": 1, "caption": "great session today",
  "att": [{ "id": "…", "kind": 0, "mime": "image/jpeg", "size": 812344,
            "key": "…32 bytes b64…", "iv": "…12 bytes b64…",
            "sha256": "…", "w": 1600, "h": 1200, "avg": "#8a7f6e" }] }
```

The payoff is in what a replay costs. `ChatRepository.replayPending`
re-encrypts the plaintext handed to it under the peer's current key with a
fresh IV — same as it always did for text. Because the attachment key lives
in that plaintext rather than being derived from the conversation key, a
replay re-encrypts a few hundred bytes of JSON, never the file. The 16 MB
video was never encrypted under the conversation key in the first place, so
there is nothing about it to redo. If the peer rotated keys between upload
and replay, the new envelope still carries the same attachment key, so the
file still opens — the attachment key's lifetime is independent of the
conversation's.

`ChatBodyCodec.encode` returns the caption unchanged when there is no
attachment — nothing moves on the wire for the ordinary text case, which is
still the overwhelming majority of messages. Detection on decode is a
guarded prefix test (`startsWith('{"note"')` and `contains('"ff":')`), never
a bare `jsonDecode`: a user who types a message starting with `{"note"` must
still see their own text, not a misparsed manifest.

> **A per-file key that lives with the message, not with the conversation,
> is what turns "resend" from a 16 MB re-upload into a 400-byte
> re-encryption.** The number that makes an IV-reuse rule survivable is
> arithmetic, not taste.

No `EncryptionVersion` bump came with this. That field describes *how*
bytes were protected — `WebCryptoChatCrypto.decrypt` is byte-in/byte-out and
genuinely cannot tell a manifest from a sentence — not *what they mean*.
Spending the version number on a body-format change would leave the next
real cryptographic scheme without one that means what it says. The
manifest's own `"ff": 1` field is where a *format* version belongs, and
that's where it lives.

---

## 4. Why the hub grew a name, not a parameter

SignalR binds hub methods by position and by arity, and fills no missing
trailing argument with a default. Adding a sixth parameter to
`ChatHub.SendMessage` would not degrade gracefully for a five-argument
caller — it fails the invocation outright, which means every shipped
iOS/Android build would have stopped being able to send anything the moment
this deployed. Hub methods cannot be overloaded either.

The fix: a new method, `SendMessageV2`, and the old signature delegates to
it with a null attachment list:

```csharp
public Task<ChatMessageDto> SendMessage(Guid clientId, string body, Guid messageId, string? iv, int encryptionVersion)
    => SendMessageV2(clientId, body, messageId, iv, encryptionVersion, null);
```

The ack contract is unchanged; the only addition is
`IChatAttachmentService.CommitAsync` running after the message is stored and
before the return. Commit is deliberately forgiving: an attachment id that
is missing, belongs to a different pair, or belongs to a different uploader
is **skipped with a warning, never thrown** — a lost message in exchange for
a tidy attachments table would be a bad trade. Commit is also one `UPDATE …
WHERE CommittedAt IS NULL`, so a replay re-commits nothing, and it does
**not** perform a `HeadObject` check — that would put an R2 round trip in
front of the ack, exactly the mistake `docs/chat-architecture.md`'s own
history warns against. A missing object surfaces later, on the
*recipient's* download attempt, as an ordinary download-failed state.

> **A hub contract is versioned by name, not by parameter, because arity
> mismatches don't degrade — they fail the call.** The five-argument path
> still has to work forever, or every build that predates this feature stops
> being able to send a message at all.

---

## 5. `createAll()` is not a migration, the second time

The chat outbox already had one documented incident with this
(`app_database.dart`'s existing comment block): `createAll()` emits
`CREATE TABLE IF NOT EXISTS` for every table at its *current* schema, so an
install that has never run the app before gets the new columns for free —
and then the explicit `if (from < N)` branch's `ALTER TABLE ADD COLUMN`
fails with "duplicate column name" on that exact install, because the
column it's trying to add is already there. Each `ALTER` needs its own
`try/catch` for this reason; a single wrapping try/catch would silently
absorb a genuinely different failure.

The outbox schema for attachments (`attachmentManifest`,
`attachmentLocalPath`, `uploadStatus`, schema 37 → 38) hit the identical
shape of bug, because it's the identical mechanism — not a coincidence, a
recurrence. It's recorded here rather than only in the code comment because
the lesson generalises past this one table: **any schema bump on a database
whose *creation* path already reflects the target schema will hit this,
every time, and the fix is always the same shape** — per-statement
try/catch, tested against both a fresh install and an upgrade from before
the column existed.

The three new columns are a second axis (`AttachmentUploadStatus`), not four
more `ChatMessageStatus` values, for a reason worth stating plainly:
`ChatMessageStatus` indices are read by **raw SQL**
(`chat_out_box_table WHERE chat_message_status != 1`) that gates the
sign-out unsynced-changes warning. Overloading that enum with
upload-in-progress states would have made sign-out miscount how much work
was actually pending.

**`app_database.g.dart`'s new columns were hand-written, not
build_runner-generated.** `analyzer` 7.7.1, pinned in this repo, cannot
parse Dart 3.13's dot-shorthand syntax used elsewhere in this codebase, so
`build_runner build` crashes before emitting anything — and its own
"delete conflicting outputs" cleanup step briefly deleted twelve *other*
tracked `.g.dart` files before the crash, all restored via `git checkout --`
before anything was lost. The hand-written columns were pattern-matched
against Drift's existing generated style for the table's other nullable
columns in the same file, and are exercised — not merely compiled — by real
migration tests running the actual upgrade path against real SQLite files.
That is meaningfully stronger evidence of correctness than "the generator
would have produced this," but it is still a manual step with no compiler
checking it against Drift's actual codegen rules, and it will silently
diverge the next time a real `build_runner` run succeeds in an environment
without this sandbox's analyzer mismatch, if that run isn't diffed against
what's here first.

---

## 6. A presigned URL is not a network call, and the signature says so

`IChatAttachmentStore.CreateUploadUrl` / `CreateDownloadUrl` are
**synchronous** on purpose. SigV4 presigning is an offline HMAC computation
over the request's own parameters — it needs no round trip to R2 at all. A
`Task<Uri>` signature on a method that never actually awaits anything is an
invitation for a future caller to `await` it inside a section of code where
a real network call would be wrong, which is exactly the mistake
`docs/chat-architecture.md` already paid for once (a database read inside
what should have been a synchronous decision). Keeping the signature
synchronous keeps that mistake from having a second place to happen.

---

## 7. E2E encryption deletes the CDN playbook

`Image.network` and `cached_network_image` — the entire ordinary Flutter
approach to remote media — are unusable here. The bytes at a mint URL are
ciphertext; HTTP caching, progressive decode and the browser's own image
cache all assume the URL's bytes are the picture, and none of that is true
once the picture only exists as AES-GCM output.

What replaces it is two tiers with genuinely different lifetimes, and
conflating them is exactly what would have made §8 below lose someone's
photos:

- **`AttachmentStore`** — permanent, native platforms only. Decrypted bytes
  written to app-private storage (never the shared gallery — the OS sandbox
  is the boundary, the same argument `docs/chat-encryption.md` §8 already
  makes for the outbox holding plaintext), indexed by a small JSON file
  rather than a new Drift table, for the same build_runner reason as §5: a
  *new* table has no existing generated code to safely pattern-match by
  hand against, so a JSON sidecar was the lower-risk choice this time,
  revisited if codegen becomes available again.
- **`AttachmentCache`** — ephemeral, every platform including web (which has
  no permanent tier at all — see below). A ~40 MB in-memory LRU in front of
  the store, deduplicating concurrent fetches for one attachment id via an
  in-flight `Future` map, so two bubbles referencing the same photo neither
  mint two download URLs nor decrypt twice.

`ChatAttachmentProvider.stateFor` never issues a network call — it only
computes what to render from state already held (§8 covers the case that
makes this matter most). `fetch`/`ensureAutoFetched` are the only paths that
touch the network, and the policy is deliberately asymmetric: **images fetch
the moment their bubble paints; every other kind — document, audio, voice
note, video — waits for a tap.** That's a data-plan courtesy first and a
Class B cost control second (§12).

**Web has no permanent tier.** There is no filesystem, and putting hundreds
of megabytes of video in IndexedDB was not judged worth the trade for a
browser workstation on ordinarily-good connectivity. The Trainer Console
therefore re-fetches within the retention window and shows expired outside
it — the one place the two clients genuinely differ, and it's stated here
rather than hidden.

---

## 8. A lifecycle rule cannot say "committed"

A bucket lifecycle rule can say "delete anything older than 45 days under
`chat/`". It cannot say "whose database row still has a null
`CommittedAt`", because the bucket has no concept of what a chat message is.
Making a lifecycle rule sufficient on its own would need a staging prefix
plus a `CopyObject` at commit time — which puts an R2 round trip in front of
the ack, the same mistake §4 already ruled out.

So the reaper is a swept table, not a lifecycle rule alone:
`ChatAttachmentReaper` runs hourly, deleting rows where `CommittedAt IS NULL
AND CreatedAt < now - OrphanGraceHours` — objects a client minted an upload
URL for and then never actually sent. A separate weekly pass reconciles the
bucket's own object listing against the table, which is the *only* thing
that catches objects orphaned by a `TrainerClient` cascade delete — that
delete removes the SQL rows and leaves the R2 objects behind, because a
foreign-key cascade has no idea an S3-compatible bucket exists.

The retention window itself (45 days, `Attachments__RetentionDays`) is an R2
lifecycle rule, and *that* rule genuinely can be a plain bucket policy,
because expiring "everything under this prefix past this age" needs no
knowledge of commit state at all. The weekly reconciliation pass is what
clears the now-dangling `ChatAttachment` row once the lifecycle rule has
already removed its object — and it deliberately **never touches the
`ChatMessage` row**. The bubble and its caption survive; only the blob does
not. That split is what makes §7's "stored / not-yet-fetched, within the
window / expired" three-way state derivable from a timestamp plus a store
miss, rather than something that has to be recorded anywhere: a `404` (or
`410`, from §0.2 below) from any cause — early reaping, the lifecycle rule,
a genuinely bad request — lands in exactly the same `expired` state a
client reaches on its own by checking `sentAt` against the window, with no
network request issued once it's past that window.

---

## 9. A presigned PUT cannot enforce a byte cap

R2 has no presigned POST, and the POST policy is the only S3 mechanism that
can bind `content-length-range` into a signature. That means the 8 MB
image/document and 16 MB video caps are enforced **client-side and declared
server-side** — the client refuses an over-cap file before sealing it, and
the mint endpoint records the declared length, but nothing stops a modified
client from PUTting more bytes than it declared.

The mitigation is a lazy `HeadObject` on the *download* mint path — a REST
endpoint, where a round trip is unremarkable — that deletes and `410`s any
object whose actual length exceeds what was declared at mint time. This is
documented rather than hidden specifically because it is a real gap: a
client that lies about its own upload size can park an oversized object
until the next time *anyone* tries to download it, and only then does it
get cleaned up.

---

## 10. What still leaks

Encrypting the bytes does not encrypt the fact that a message had bytes.
Three new signals exist per attachment that didn't before: that a message
carried one, its ciphertext size (±16 bytes for the GCM tag), and its
upload timestamp.

Size is the only genuinely new signal, and it's coarse: 40 KB is plainly a
voice note, 12 MB plainly a video — it does not distinguish two photos of
similar dimensions from each other. This is accepted on the same grounds
`docs/chat-encryption.md` §8 already accepts message timing: the realistic
adversary here is a database dump or a subpoena, and a rough size-and-time
profile is a smaller disclosure than the `ChatMessages` timing pattern
that's already there. The known mitigation — padding ciphertext sizes to a
fixed set of buckets rather than leaving them exact — is **not built**; this
is where it would go if the size signal ever needs closing.

The one thing that stopped leaking, as a side effect of §2's compatibility
fix: whether a message was a photo or a voice note used to be visible on
the server via the (unwritten, but present) `MediaType` column. It is now
inside the ciphertext, full stop. Compatibility forced a privacy
improvement nobody set out to build.

---

## 11. Where we told the truth instead of shipping a fake

Six platforms and five media kinds is thirty combinations, and a few of
them are genuinely not covered — stated here rather than quietly degraded:

- **Voice recording is unavailable on Linux and on web.** Linux needs an
  external recording binary this repo doesn't bundle
  (`ChatComposer._micAvailable`), so the mic affordance is simply hidden
  there — a platform capability, not a bug. Web is deferred for a sharper
  reason: Chrome's `MediaRecorder` emits `audio/webm;codecs=opus`, and iOS
  cannot decode that. A trainer recording a voice note in the browser that
  their iPhone client then cannot play back is worse than not offering
  recording at all, so web users attach an audio *file* instead — the
  "Audio file" entry in the same attach sheet, using the ordinary file
  picker rather than the recorder.
- **Video posters are best-effort, not guaranteed.** The plan anticipated
  capturing one via `media_kit`'s `Player.screenshot()` at pick time; it
  wasn't built in this pass, and a video bubble shows its `avg` colour
  placeholder plus a duration badge until played, which is honest about
  what's actually there rather than a poster that sometimes silently fails
  to appear.
- **`media_kit` over `video_player` was the harder package, deliberately.**
  `video_player` has no Windows or Linux implementation at all, so it was
  never a candidate for "video plays inline everywhere." `media_kit`
  (libmpv-backed) does — Android, iOS, macOS, Windows, Linux, and a web
  fallback to an HTML5 `<video>` element that needs a URL rather than
  bytes, bridged by a `Blob` URL built with `package:web`
  (`video_blob_url_web.dart`) rather than the deprecated `dart:html`.
  Picking the package with genuine desktop coverage is what let "video
  plays inline on six platforms" be a true sentence instead of "…except on
  the two desktop platforms, where you get a button that opens your system
  player."

> **A capability that works on two platforms out of six, presented as if it
> works everywhere, is a support burden wearing a feature's clothes.** Every
> gap above is a `!kIsWeb`/`TargetPlatform` check with a comment pointing
> here, not a silent degrade a trainer discovers by filing a ticket.

---

## 12. "Like WhatsApp" was two mechanisms, and a plan can ship half of one

An earlier pass of this plan specified a 45-day server-side retention window
and stopped there. That is not what WhatsApp actually does, and shipping
only that half would have meant chat media genuinely vanishing forty-five
days after it arrived — a worse outcome than the feature having no
retention policy at all, because it looks like a bug rather than a
documented limit.

WhatsApp's actual behaviour is two mechanisms, not one: received media
auto-downloads to **permanent** device storage and stays there indefinitely
— that's the photo still openable two years later — and *separately*, the
server-side blob expires after roughly a month. The 45-day expiry is only
ever visible when the local copy is *also* gone: a reinstall, a second
device, or a manually cleared cache. §7's two-tier store (`AttachmentStore`
+ `AttachmentCache`) and §4b's storage-management screen exist specifically
because the server-side half is not survivable as a product decision
without the device-side half sitting next to it.

> **When you copy a system's headline parameter, check which of its other,
> unstated parts that parameter was only survivable because of.** "45-day
> retention" was never the whole design; it was one number inside a design
> whose other half made losing data at 45 days invisible to a user still
> holding the app.

---

## 13. The billing rules that are not the price list

Verified against Cloudflare's own documentation rather than assumed, because
the unit price alone doesn't tell you what a design actually costs:

- **Deletes are free.** `DeleteObject` and `AbortMultipartUpload` are in
  R2's free-operations list, so both the orphan reaper and the retention
  lifecycle rule cost nothing in operations, however often they run.
- **`PutObject` is Class A** ($4.50 per million, 1M free); two PUTs per
  attachment (one for the file, one for its thumbnail where present) is
  comfortably inside the free tier at this feature's expected volume.
- **`GetObject` *and* `HeadObject` are both Class B** ($0.36 per million,
  10M free) — which makes §9's oversized-object check a small, real,
  billable cost per download mint, not a free safety net.
- **Storage bills on the average of *peak per day*.** The retention rule
  (§8) reducing the bill happens promptly on the schedule it runs, not only
  at month's end.
- **Concurrent writes to the *same* object key are capped at
  1/second** (HTTP 429). `resumeAttachmentUploads` and a manual retry both
  re-PUT the same object key on the same attachment id, so that retry path
  needs per-key backoff rather than a tight loop — distinct attachments use
  distinct keys and are unaffected by this cap.
- **The Cloudflare account-management REST API is rate-limited to 1,200
  requests per 5 minutes per account and is not the same thing as the S3
  API.** `IChatAttachmentStore.ListKeysAsync` uses `ListObjectsV2` against
  the S3 endpoint specifically to avoid ever touching the management API at
  runtime — that API returning `Please enable R2` is a real, previously
  observed failure mode for code that reaches for it by habit.

None of this changes the design; all of it is why the design that got built
doesn't have a surprise line item in it three months from now.

---

## 14. Operations nothing in CI covers

Two manual steps have no automated check, and both fail silently rather
than loudly if skipped:

- **The R2 bucket needs a CORS policy** — PUT/GET, the console's web
  origin, `content-type` allowed, `etag` exposed. Without it, a browser
  upload fails its CORS preflight and nothing in the application code says
  why; it looks like a network failure from the browser's own network tab.
- **The bucket needs a lifecycle rule** expiring objects under `chat/`
  older than `Attachments__RetentionDays`. This is what makes §8's
  retention story true at all — the reaper's reconciliation pass cleans up
  *after* the rule has already removed the object, it does not itself
  enforce the window.

`Attachments__R2__{AccountId,Bucket,AccessKeyId,SecretAccessKey}` follow the
existing FCM/CORS pattern in `deploy.yml`: appended conditionally, with a
`::warning::` when unset, so a missing secret degrades the feature
(`Attachments__Provider` falls back to `disabled`) rather than failing the
deploy.

---

## 15. Three bugs that only a real browser found

Every unit and widget test for this feature passed from the day it was
written. Phase 7b — a real Playwright pass driving the built web bundle
against a seeded local API (`Attachments__Provider=local`, per
`docs/e2e-playwright.md`) — found three genuine defects anyway, none of
which any of that coverage could have caught, because none of them is
reachable without a real browser, a real HTTP stack, and a real second
signed-in session. `e2e/tests/chat-attachments.spec.ts` is where they were
found and is what now guards against them recurring.

**An enabled button with no name.** `ChatComposer`'s attach `IconButton`
set `tooltip: attachEnabled ? null : l10n.chatAttachmentsUnavailable` —
a tooltip only in the *disabled* state, on the theory (never written down)
that the icon alone was enough otherwise. `Icon(Icons.add_rounded)` carries
no `semanticLabel`, so the enabled button's accessible name was empty: a
screen reader announced "button", nothing else, and a Playwright
`getByRole('button', { name: … })` query could not find it either — the
same invisibility, for the same reason, on both sides. Widget tests never
exercise the button by role or name (they drive it, when they drive it at
all, through the picker seams), so nothing failed. Fixed by giving the
button a real label, `chatOpenAttachMenu` ("Add attachment"), in both
states — the same `tooltip:` mechanism the existing code comment already
explains is required for a screen reader to see it on web at all.

**Every attachment upload silently failed in a browser.**
`ChatAttachmentTransfer.upload` set `Headers.contentLengthHeader` explicitly
on every PUT, on every platform, because a `Stream` body has no
otherwise-knowable length. On web, `dio_web_adapter` sends requests through
the Fetch API, and `Content-Length` is on [the Fetch spec's forbidden
header list](https://fetch.spec.whatwg.org/#forbidden-request-header) —
setting it throws before the request leaves the page. The failure crossed
two silences at once: dio wraps it as a `DioException` with no `response`,
which `classifyAuthError`-style code (here, the attachment sender's own
error handling) can only report as a generic "upload failed", and
`ApiClient`'s own error logging goes through `Logger()`, whose default
filter drops everything below debug builds — so a release build, which is
what a web bundle always is, printed nothing at all. No widget test could
have caught this: `ChatAttachmentSender` is always exercised through a
`FakeChatAttachmentTransfer` there, which never touches `dio_web_adapter`
or the Fetch API's header restrictions. It took a real browser sending a
real request to see it fail with no explanation. Fixed by omitting the
header on web (`kIsWeb`) and letting the browser compute it from the body,
keeping it on native platforms where it's still required.

**The local dev store's own signature never matched.** This is the same
shape of bug §1 opens with — code that had never run. `LocalDiskChatAttachmentStore`
exists specifically so a developer or this Playwright suite can exercise a
real upload/download round trip without an R2 account (§7's two-tier store
made this possible in the first place). Its presigned URL embeds the object
key with `Uri.EscapeDataString`, turning the key's internal `/` into `%2F`
— and ASP.NET Core's `{*objectKey}` catch-all route parameter does not
decode a `%2F` back into `/` when binding it, by design, so an encoded
slash inside one path segment can never be mistaken for a literal separator
during routing. `Sign()` HMACs the raw key; `ValidateToken` was given the
still-encoded one. Every signature check failed, silently, as a plain 403 —
correct behavior for a tampered or forged URL, wrong diagnosis for a key
nobody tampered with. `FitTracker.Api.Tests` never catches this class of
bug for the same reason `EnsureCreated()` misses a migration drift (§5):
building the model in memory and calling a service method directly skips
routing entirely, so a value that round-trips cleanly in a unit test never
passes through the URL encode/decode step that broke it. Fixed by decoding
the bound route value back to the raw key — `Uri.UnescapeDataString` —
before validating or touching the filesystem, in both `PutLocal` and
`GetLocal`.

**The general shape.** All three bugs lived at a boundary this feature's
own test suite structurally cannot cross: real ARIA semantics in a real
DOM, a real browser's Fetch implementation, and real ASP.NET Core routing.
Every fake and seam built for this feature (§B.2's `AttachmentCrypto`,
`FakeChatAttachmentTransfer`, `InMemoryChatAttachmentStore`) is correct and
was built for good reasons — but a fake, by construction, cannot fail the
way the real thing fails at an integration boundary it was built to skip
past. None of these three would have been caught by *more* unit tests
without first suspecting they existed; they were only found by actually
running the feature.

- **Size-bucket padding** for the ciphertext-size leak (§10) — not built.
- **Poster-frame capture** at pick time for video (§11) — not built.
- **Test coverage for `chat_push_decoder.dart`** — it has none, before or
  after this feature; `ChatKeyStore` and `WebCryptoChatCrypto` are
  constructed directly inside `decodeChatPush` rather than through an
  injectable seam, and building fake infrastructure for that was judged
  disproportionate to the manifest-decoding change itself.

---

## 14. A permission is not just a permission — the device catalog shrank

The release that shipped this feature (1.0.2+21) pulled the app from the
Google Play catalog on 18 devices, discovered only from the Play Console's
"unsupported devices" warning on the *next* upload — nothing in the build,
the tests, or the diff itself said anything was wrong.

`record` (voice notes) requests `RECORD_AUDIO`. `image_picker` (photos and
video) touches the camera. Neither permission is declared directly in this
app's own `AndroidManifest.xml` — they arrive transitively, merged in from
each plugin's own manifest at build time. That merge is exactly the point:
Android's manifest merger doesn't stop at permissions. For a set of
permissions it recognises as hardware-backed (`RECORD_AUDIO`, `CAMERA`
among them), it silently synthesizes a matching `<uses-feature>` entry —
`android.hardware.microphone`, `android.hardware.camera` — and the default
for a `<uses-feature>` with no `android:required` attribute is `true`. Play
reads a `required="true"` feature as a hard install-time filter: it simply
stops offering the app to any device that doesn't report that hardware.
Chromebooks, some tablets, some set-top and in-car Android targets have no
microphone or camera at all, and permission-triggered though this was, none
of them are devices ForgeForm has any reason to exclude — attachments are
one optional feature among many, not a requirement to use the app.

Nothing in the type system or the test suite has any way to know this. A
`<uses-feature>` requirement isn't a compile error, a runtime exception, or
a failing assertion — it's a filter Google Play applies to its device
catalog, evaluated against a manifest that was itself assembled by a build
step neither the plugin author nor this app's author fully controls alone.
The manifest merger's behavior here is documented, but it is documented as
an Android platform behavior, not surfaced anywhere in `record`'s or
`image_picker`'s own README, changelog, or API surface — there is no
signal at the point you add the dependency that it just changed who your
app is offered to.

The fix is a merge override, not a permission removal: this app's own
`AndroidManifest.xml` now explicitly declares
`android.hardware.microphone`, `android.hardware.camera`, and
`android.hardware.camera.autofocus` with `android:required="false"`. An
app-level declaration always wins the manifest merge over a
library-contributed one for the same feature name, so this doesn't touch
what `record` or `image_picker` declare — it just overrides the
`required` value Play ultimately sees. The permissions themselves are
still requested and still work identically on devices that do have the
hardware; a device without it just can't use that one feature, exactly as
intended.

**The general lesson.** Adding a plugin that touches a piece of hardware
(microphone, camera, NFC, Bluetooth, sensors) is not just an API surface
change — it is a manifest change with its own default policy, and that
policy defaults to *excluding hardware-less devices* unless the app
explicitly says otherwise. This is easy to miss because the cost isn't
paid by the developer or by CI; it's paid silently, as a shrinking device
catalog, and the only place it surfaces is a warning on the *next* Play
Console upload — by which point the previous release has already gone out
under the narrower catalog. Any dependency added for its permission,
rather than for a `<uses-feature>` it declares itself, is worth checking
against Android's own list of permissions that imply a feature
requirement, and declaring the override up front rather than after Play
reports the drop.

---

## 16. The capabilities contract that was written down once and enforced nowhere

`DisabledChatAttachmentStore`'s own remarks, written when §1's provider
switch shipped, already state the deal plainly: "the one caller of this
interface always checks `IsConfigured` first via the capabilities endpoint
and never reaches these when it is false." `ChatAttachmentController` is
that one caller, and it never did the check either — it went straight to
`_attachmentService.MintUploadAsync`, which went straight to
`_store.CreateUploadUrl`, which is exactly the method the disabled store
throws from.

That half of the contract turned out to be the easy half, and this document
already had a section for it. The half nobody wrote down as a job at all was
the *client's*: `GET api/chat/attachments/capabilities` had existed since
this feature's first commit, `ChatAttachmentApi.fetchCapabilities` was a
real, working method — and had exactly zero callers anywhere in `lib/`.
`ChatComposer.attachmentsEnabled` defaulted to `true`, no call site ever
passed it a different value, and the attach button was offered on every
build regardless of what the server had to say about it.

Two independently-correct pieces, a real capabilities endpoint on one side
and a documented assumption about it on the other, and the wire between
them was simply never run. Deployed with no R2 secrets configured — which
is to say, deployed exactly as this project's own Cloud Run revision was —
this was the whole failure: attach button shown, mint throws, 500,
"upload failed, double tap to retry," and a retry that mints the identical
request and gets the identical 500, forever. Nothing in either test suite
caught it, because nothing exercised the capabilities response at all:
`FakeChatAttachmentSender` in the Dart tests replaces the entire
mint→PUT triangle below where a capabilities check would sit, and every
`FitTracker.Api.Tests` fixture wires up `InMemoryChatAttachmentStore`,
which reports `IsConfigured => true` unconditionally — there was no test
configuration in which the disabled path was ever the one running.

> **Writing "the caller is expected to check first" into a doc comment is not
> the same claim as a test that fails when nobody does.** Every fixture in
> both suites made the assumption true by construction, which is exactly the
> condition under which a missing check produces no failure anywhere until
> a real deployment is missing something a fixture never bothers to omit.

The fix closes the loop on both ends rather than trusting either alone.
`ChatProvider` fetches capabilities once, alongside `ChatRepository.prepareKeys()`,
and refreshes on every reconnect; it starts and falls back to
`ChatAttachmentCapabilities.disabled` — fail-closed, not fail-open — so a
transient failure to ask hides the button rather than reproducing the
original bug in a new disguise. `ChatAttachmentService.MintUploadAsync`/
`MintDownloadAsync` now check `_store.IsConfigured` themselves, before
calling anything that assumes it, and return a `Disabled` outcome the
controller maps to `503 { error: "attachments_disabled" }`. Belt and
braces: a client that correctly hides the button never sends the request,
and a server that correctly checks itself never throws if one somehow gets
sent anyway — a stale cached capabilities value, an older build, a race
between the check and a mid-session config change. Neither guard was
built as a substitute for the other; the whole point of the original gap
is that "one side is supposed to handle it" is exactly the sentence that
stopped being true unnoticed.

While closing this, two adjacent mismatches in the same neighborhood
turned out to share a root cause with it — a client-side number and a
server-side number that were each individually correct and jointly wrong:

- **The byte caps were being compared in different units on each side.**
  The client checked a file's *plaintext* size against the cap
  (`ImageDownscale`, the composer's own picker checks); the server checks
  the *ciphertext* length the client declares at mint time
  (`ChatAttachmentService`), which is sixteen bytes larger — AES-GCM's
  authentication tag. A file within that sixteen-byte margin of a cap
  passed the client's check, sealed, wrote its outbox row, and only then
  came back `attachment_too_large` — indistinguishable, from the user's
  seat, from any other "upload failed." `ChatAttachmentCapabilities.plaintextCapFor`
  now does the subtraction in exactly one place, and both the image
  downscaler and every picker compare against it rather than against the
  server's own raw number.
- **Voice notes had no client-side size check at all** — the one picker
  path with nothing guarding it, sized against the *image* cap
  server-side because a voice note shares the smaller ceiling with every
  kind but video. At the recorder's 64 kbps that ceiling arrives at
  roughly seventeen minutes, past which `retryMessage`'s "double tap to
  retry" re-mints the identical declared length and fails identically —
  a bubble with a retry affordance on it that could not, structurally,
  ever succeed. Recording now stops itself at a fifteen-minute ceiling,
  with the byte check behind it as the belt to that suspender's braces,
  the same two-layer shape as the capabilities fix above: a limit
  enforced where the mistake would otherwise be made, backed by a check
  where it would otherwise be discovered too late to matter.

### The R2 configuration checklist this incident makes worth writing down

None of the following is new policy — every piece is already documented
somewhere in this file or in `deploy.yml`'s own comments. What was missing
was gathering it into one list a person actually configuring the bucket
can work through:

1. **The four `R2_*` repository secrets** (`R2_ACCOUNT_ID`, `R2_BUCKET`,
   `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`) — §A.7. All four together, or
   `Attachments__Provider` never becomes `r2` at all.
2. **`R2_EU_JURISDICTION`**, set to match how the bucket was *actually*
   created — see below. Left unset, it now defaults to `true`, matching this
   deployment's actual bucket; a future bucket created without explicitly
   choosing EU jurisdiction needs this set to `false` explicitly, since the
   default is a fact about *this* deployment, not a platform-wide one.
3. **A CORS policy on the bucket** — PUT/GET, the console's web origin,
   `content-type` allowed, `etag` exposed. Missing this fails a browser
   upload at the preflight, with nothing in the application's own logs to
   say why — it looks like a plain network failure from the browser's own
   network tab, not a bucket configuration gap.
4. **A lifecycle rule** expiring objects under `chat/` older than
   `Attachments__RetentionDays` — §A.8. Scoped to that prefix and never the whole
   bucket: trainer demo videos live under `exercise-media/` in the same bucket
   (`docs/exercise-demo-videos.md`), and a bucket-wide rule would delete them. This is what makes the retention
   story true at all; the reaper's reconciliation pass only cleans up
   *after* this rule has already removed the object, it does not enforce
   the window itself.

Skipping any one of these degrades the feature rather than failing the
deploy — by design, the same posture `IPushSender`'s disabled state
already established — which is exactly why a checklist earns its place
here: a silent degradation has no failure to point back at this list from.

### The jurisdiction default that would have reproduced this bug a second time

`Attachments:R2:EuJurisdiction` governs which of two possible hosts a
presigned URL is signed against —
`<accountId>.r2.cloudflarestorage.com` or the `eu.` variant. It originally
defaulted to `true` with no bucket yet in production to check that against;
Cloudflare's own platform default, for a bucket created without explicitly
choosing the EU jurisdiction, is the non-EU host, so that first default was
wrong for an *ordinary* bucket. Once the bucket for this deployment was
actually created, it turned out to genuinely be EU-jurisdiction — so the
default was set back to `true`, but now as a fact about this specific
deployment's bucket rather than an assumption about Cloudflare's platform
default. A future bucket created the ordinary way still needs
`R2_EU_JURISDICTION` set to `false` explicitly; the code default only ever
describes *this* deployment, never the platform's.

The failure mode is the same shape as the missing capabilities check, and
worth naming as the same shape rather than a coincidence: **presigning is
an entirely offline computation** — `R2ChatAttachmentStore.CreateUploadUrl`
never makes a network call, it computes a SigV4 signature locally
(§6) — so the mint endpoint returns `200 Ok` with a confidently
wrong URL, and the API's own logs show nothing amiss. The failure surfaces
only on the client's subsequent PUT or GET, as a bare connection or auth
failure with no server-side log entry to correlate it against. `deploy.yml`
now also warns at deploy time if `Attachments__Provider` is about to become
`r2` while `R2_EU_JURISDICTION` is left unset, so this default is inherited
by an explicit decision rather than silently, whichever way it's set.

> **A value that is only ever wrong via a request that never leaves the
> process is a value no server-side log will ever implicate.** Presigning's
> whole appeal — no round trip before the ack, no R2 dependency on the hot
> path — is also what makes a wrong configuration invisible exactly where
> people look first.

---

## 17. A callback that is `null` and a label that says "Open" type-check identically

Three chat attachment affordances were promises with nothing behind them.
A stored photo's tile had a `GestureDetector` with a real `onTap` slot and
nothing ever passed into it. A stored video played inline and had no way
to go further. A stored document's subtitle read `l10n.chatAttachmentOpen`
— the literal word "Open" — while the tile's `onTap` was the same `null`
the photo's was:

```dart
case AttachmentPhase.uploading:
case AttachmentPhase.downloading:
case AttachmentPhase.stored:
case AttachmentPhase.expired:
  attachmentTap = null;
```

Nothing here is a type error. `VoidCallback?` being `null` is exactly as
valid a value as a working closure, and a `Text('Open')` widget doesn't
know or care whether anything happens when its ancestor is tapped. The
document tile had, in effect, a passing test already: it rendered the
right word. **A state whose only affordance is a string a human reads is a
state nothing but a human reading it can catch.** The failure mode this
section is about — a compiler and a green suite with nothing to say about
a genuinely broken feature — is exactly the shape `docs/chat-encryption.md`
and `docs/sync-account-switch-duplication.md` warn about elsewhere in this
codebase, applied to UI rather than to data.

### Why the gesture is a platform split, not a live one

The feature request was "double-click a picture or video to expand it,
tap a file to open it." Read literally on a touchscreen, a double-tap is
not a gesture anyone reaches for by habit — it competes with the OS's own
double-tap-to-zoom on some platforms and simply isn't how a phone user
expects a photo to open. So the rule actually shipped is a *platform*
split: web and desktop (mouse-driven, where a click and a double-click are
two unambiguous, habitual gestures) use a double-click to expand and leave
a single click doing whatever it already did; Android and iOS, which have
no competing single-tap action left once an attachment is downloaded, use
a single tap.

```dart
AttachmentGestureMode attachmentGestureMode() =>
    kIsWeb ||
            defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux
        ? AttachmentGestureMode.pointer
        : AttachmentGestureMode.touch;
```

This is deliberately a **platform** predicate, the same shape as
`ChatComposer._cameraAvailable`/`_micAvailable`, not a *live input device*
one. Sniffing `PointerDeviceKind` from a `Listener` so a tablet with a
mouse plugged in switches mid-session was rejected: it would change what a
tap does without anything on screen announcing the change, and — the
sharper problem — there would be no way to spell "this device's current
input mode" into a screen-reader semantics value the way a fixed platform
predicate can be (see below). The honest cost, stated rather than hidden:
`kIsWeb` alone puts a phone's mobile browser in *pointer* mode, matching
the feature request's literal wording ("on web a double-click expands")
over trying to also detect touch-on-web, which Flutter has no reliable
static signal for.

### The gesture arena, as a mechanism rather than a warning

Wiring both `onTap` and `onDoubleTap` on the same `GestureDetector` is not
"a slightly slower single tap." `DoubleTapGestureRecognizer` calls
`GestureArenaManager.hold()` the moment the first pointer-down arrives,
which blocks the arena's *sweep* — the mechanism that would otherwise let
`TapGestureRecognizer` win on pointer-up — until `kDoubleTapTimeout`
(300ms) elapses with no second tap, or a second tap actually arrives and
the double-tap recognizer wins outright. A single tap in that
configuration is not delayed by "some overhead"; it is structurally
withheld from firing at all until the arena resolves one way or the other.

The reason this feature can accept that cost at all is that the matrix of
gesture/phase/kind combinations has exactly **one** cell where both
gestures are actually live at once. A photo's single-tap action
(fetch/retry) exists only *outside* `stored`, and its expand action exists
only *inside* `stored` — the two are never both wired on the same tile at
the same time, so `onDoubleTap` is `null` whenever `onTap` matters and vice
versa. A document never gets a double-tap branch at all — it has no
competing single-tap action to protect once stored. That leaves **a stored
video on a pointer platform**: single click plays inline (preserving the
feature's pre-existing behaviour), double click plays and jumps straight
to fullscreen. There, `onTapDown`/`onTapUp`/`onTapCancel` — which fire
before the arena resolves, unlike `onTap` — drive an immediate 8% scale
press effect, so the 300ms the arena is genuinely withholding `onTap` for
reads as "the app responded," not as "nothing happened."

### `excludeSemantics: true` is a trapdoor under any semantics node added below it

`ChatBubble`'s outer `Semantics` node — the one carrying the whole spoken
value ("Photo, double tap to open, sent 9:07 AM") — is built with
`excludeSemantics: true`. That flag drops *every descendant semantics
node* from the accessibility tree it builds. Before this change that was
invisible, because nothing below it ever tried to declare its own
semantics action. The moment a tile gains a real tap action worth
announcing, `excludeSemantics: true` becomes exactly the kind of trap a
type system has no way to flag: a `Semantics(onTap: ...)` added three
widgets down inside `_PhotoTile` would compile, would render, and would be
silently discarded by its own ancestor.

The fix is not to relax `excludeSemantics` — the whole point of that flag
is that the *value* string already says everything ("uploading," "tap to
download," now "double tap to open"), so a screen reader hearing both the
value *and* a pile of child widget descriptions would be hearing the same
thing twice. The fix is that the one node whose action can ever reach an
assistive technology gets the action:

```dart
Semantics(
  value: semanticsValue,
  onTap: attachmentOpen ?? attachmentTap,
  excludeSemantics: true,
  child: ...
)
```

This has a side effect worth stating rather than treating as incidental:
before this change, **no chat attachment's fetch or retry action was
reachable by a screen reader either**, on any platform, in any phase. A
screen reader's "activate" gesture sends a `SemanticsAction.tap` to the
currently focused node — it does not synthesize a raw touch at a screen
coordinate the way a sighted user's tap does — and with no `onTap` on the
one node that mattered, there was no action to receive it. Wiring
`attachmentOpen ?? attachmentTap` here fixes that as a byproduct, not just
the new expand/open affordance.

The fix has a stated limit rather than a silent one: a **stored video's**
fullscreen entry is not reachable this way. It lives entirely inside
`_VideoTileState`, which owns the `Player`, the `GlobalKey<VideoState>`,
and the decision of whether playback has already started — none of which
`ChatBubble` has a handle on. Threading that trigger up would mean a
command object (`ChangeNotifier`-shaped, the same idea as a
`ScrollController`) passed down through `ChatAttachmentContent` for
exactly one tile's exactly one gesture. That was judged not worth building
for this pass — YAGNI, per this repo's own working conventions — and is
recorded here as a real, known gap rather than quietly left unfixed: a
screen reader on a pointer platform can reach a stored video's inline play
(inherited from the same `attachmentTap`-was-never-reachable gap above,
now also fixed) but not its fullscreen entry specifically.

### `ref.name` crossed from *rendered text* to *filesystem path*, and the compiler had nothing to say about that either

`ChatAttachmentRef.name` and `.id` are both client-generated by whoever
*sent* the message — see `ChatAttachmentRef`'s own doc comment. Before this
change, `name` was only ever drawn as a `Text` widget and `id` was only
ever used as a lookup key into in-memory maps. Nothing needed to distrust
either, because nothing downstream could turn a hostile value into
anything worse than an ugly label.

Opening a document changes that: the decrypted bytes have to land
somewhere on disk with a real name before the OS can be asked to open
them, and *that* is where a peer choosing `../../../etc/whatever` as an
attachment's display name stops being cosmetic. `safeAttachmentFileName`
takes the *last path segment only* (defeating any number of `../` or
`..\` prefixes in one step, on either separator), strips control
characters and the characters Windows forbids outright, rejects Windows
reserved device names (`CON`, `NUL`, `COM1`, …) with or without an
extension, strips trailing dots and spaces (which Windows silently drops,
so `report.pdf.` is not the file that would have been validated), and
falls back to an id-derived name — itself sanitised the same way, since a
fallback built from an unfiltered `ref.id` would just relocate the same
bug — when nothing survives.

Auditing "does this function accept peer-controlled input" turned up three
call sites that were *already* interpolating `ref.id` directly into a
path, and had been since the video and audio tiles first shipped:

```dart
// before, in three places:
'${dir.path}/chat_video_${widget.ref.id}.bin'
'${dir.path}/chat_audio_${widget.ref.id}.bin'
'$base/$id.bin'   // AttachmentStore._filePath — permanent, not temp, storage
```

None of these were exploitable in the way a document's real name is — a
`.bin` extension forces a fixed suffix, and the id format in practice is a
UUID — but "in practice" is exactly the kind of guarantee that holds until
the day a client (this one, or a future compatible one) stops guaranteeing
it, and the *store* one writes into permanent, not temporary, app-private
storage. All three now route through the same `safeAttachmentIdSegment`
the document opener uses, at no behavioural cost to an ordinary UUID id
(which is already made entirely of characters the sanitiser keeps).

> **A field's trust level is a property of what reads it, not of where it
> came from.** `ref.name` and `ref.id` did not change when they crossed
> from "rendered as text" to "used as a path" — only the cost of ignoring
> where they came from did. The general check worth applying elsewhere in
> this codebase: any peer-supplied string that starts appearing inside a
> path, a shell argument, or a query needs the same audit, regardless of
> how innocuous its use looked when it was only ever printed.

### Why the desktop open path doesn't use the plugin added for Android/iOS

`open_filex` is the dependency this feature adds, and it is scoped to
Android and iOS only — never called, and on web never even imported (see
below), on the other four targets. Its own desktop implementation matters
here specifically because of *how* it opens a file there:

```dart
// open_filex's own platform.dart, roughly:
if (Platform.isWindows) {
  final process = await Process.start('cmd', ['/c', 'start', '', filePath]);
}
```

`filePath` is built from a name the *peer* chose. `Process.start` with an
argument list (as opposed to a shell string it parses itself) is normally
safe from injection regardless of the argument's content — but routing
through `cmd /c start` puts a real shell in the path anyway, and this repo
already sanitises the name before it gets there for the reason above, not
because this one call site needed a second reason. Rather than lean on
that sanitising alone, the desktop path in `attachment_opener_io.dart`
uses `url_launcher`'s `launchUrl(Uri.file(path))` instead — which resolves
through `ShellExecuteW` / `NSWorkspace.open` / `g_app_info_launch_default_for_uri`,
none of which interpret the path through a shell at all. Belt and braces:
the sanitiser guards the name, and the launch mechanism on the platform
most exposed to the risk guards the mechanism too.

### Why video fullscreen reuses the player instead of opening a second one

A route-owned second `media_kit.Player` for a stored video would mean
decoding the same up-to-16MB file twice and holding two copies of it in
memory at once, for no benefit — the inline player already has the file
open and mid-playback. `media_kit_video`'s own `VideoState` exposes
`enterFullscreen()`, which pushes its own zero-duration-transition route
around the *same* `Player`/`VideoController` this tile already created:

```dart
final _videoKey = GlobalKey<mk_video.VideoState>();
// ...
mk_video.Video(key: _videoKey, controller: controller, ...)
// ...
await _videoKey.currentState?.enterFullscreen();
```

The trap here is timing, not API surface: `GlobalKey.currentState` is
`null` until the `Video` widget carrying that key has actually been built
with it — and `setState()` only *schedules* that build for the next frame,
it doesn't perform it inline. Calling `enterFullscreen()` immediately
after the `setState()` that first creates the player reaches a `null`
state and does nothing, silently — a failure that looks exactly like
"fullscreen isn't supported on this platform" rather than what it actually
is, a one-frame race. The fix is a `WidgetsBinding.addPostFrameCallback`
between the `setState` and the fullscreen call, so the callback runs after
the frame that actually mounts the keyed widget.

### The manifest permissions §14 didn't already cover

`docs/chat-attachments.md` §14 (above) is about `RECORD_AUDIO` and camera
permissions this app **needs**, arriving with an Android
`<uses-feature required="true">` side effect nobody asked for — the fix
there was to soften that requirement, not to remove the permission, which
is still requested and still used.

`open_filex` contributes a different shape of problem: `READ_EXTERNAL_STORAGE`,
`READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO` and `READ_MEDIA_AUDIO`, merged into
this app's manifest at build time the same way §14's permissions were —
but this app never needs any of them. Every path ever handed to
`OpenFilex.open` here is `getTemporaryDirectory()`-rooted, i.e.
app-private, and `open_filex`'s own Android implementation
(`pathRequiresPermission()` in `OpenFilePlugin.java`) only asks for one of
these permissions when the path sits *outside* the app's own sandbox —
which never happens here. Left merged in, they would sit on the Play
listing unused and pull the app into Play's photo-and-video permissions
declaration policy for a capability the app doesn't actually exercise.
The fix this time is `tools:node="remove"` on each — not a softened
requirement, an outright removal, because unlike §14's case there's no
legitimate use to preserve:

```xml
<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" tools:node="remove" />
```

Same underlying lesson as §14 — a merged manifest is a build-time surface
neither this app's code nor its tests can see — with the opposite fix,
worth keeping distinct: §14 is "needed, but Android's default policy for
it was wrong"; this is "not needed at all." Conflating the two would have
meant either loosening a real requirement that still exists, or leaving
four unused permissions sitting on the store listing because "that's what
§14 already handled."

> **The general lesson.** A capability that has an obvious "it either
> works or it visibly doesn't" failure mode (fullscreen video, the
> gesture split) earns a comment explaining the mechanism once it's
> understood. A capability whose only failure mode is a promise with
> nothing behind it — a null callback under a label that says "Open," a
> `Semantics` action a descendant can never actually register — earns
> nothing from the compiler or the test suite unless a person writes the
> test that says the word and the action must agree.

---

## 18. Eight things found by reading this code for another feature

Trainer-attached demo videos (`docs/exercise-demo-videos.md`) were designed to
reuse this store, and the first step of that design was reading everything the
store touches as a stranger would. It turned up eight defects. None had failed
a test, thrown in production or been reported, and the shape of that silence
is the useful part, so each is written down with why nothing said anything.

| # | What was wrong | Why nothing noticed |
|---|---|---|
| 1 | The weekly reconciliation sent every object key in the bucket to Postgres as one `IN (…)` list | Postgres caps a statement at 65,535 parameters. No bucket in any test or in production is anywhere near that, so the query was correct at every size anyone had run it at |
| 2 | Deleting an account removed its `ChatAttachment` rows by foreign-key cascade and left the blobs | A cascade has no idea a bucket exists. The weekly sweep would collect them eventually, so the leak was always bounded and never visible |
| 3 | `GET attachments/{id}/url` answered 403 to a stranger and 404 to a missing id | Both are reasonable answers on their own; the leak is only in their difference, and no test compares two responses to each other |
| 4 | Every picked video was labelled `video/mp4` | Nothing downstream reads the label to play the file (the server holds ciphertext and the player sniffs the container), so a wrong label was inert until a file was saved or opened outside the app |
| 5 | `ChatAttachmentTransfer.upload` took an `onProgress` that no caller passed | A parameter nobody supplies type-checks, and "the ring spins" looks like progress |
| 6 | The bubble expired at a hard-coded 45 days while the server reported its own window in capabilities | The two numbers agreed, so the duplication cost nothing until someone changes one |
| 7 | The local dev store's path check was `StartsWith(root)` | `/data/store2/x` starts with `/data/store`. Keys are server-derived, so no real request could reach it |
| 8 | A comment named a file that does not exist | Comments are not compiled |

### What the fixes are, and the decisions in them

**1. Chunks of 1,000** (`ChatAttachmentRepository.KeyLookupChunkSize`). The test
seeds more than one chunk's worth and asserts both that the right keys survive
and that the lookup really was split (via `QueryCounter`), because correctness
alone would pass against the old code on SQLite, whose parameter limit is far
higher than Postgres's.

**2. Keys are read before the user is deleted.** `AuthService.DeleteAccountAsync`
collects the object keys of every attachment in the user's relationships
(either role: deleting a relationship removes the other party's attachments
too), deletes the user, then deletes the blobs. The order is forced: once the
cascade has run nothing can say which blobs were theirs. The bucket call comes
after the commit and is swallowed with a warning, because the account is
already gone and a failed deletion helps nobody; the reconciliation sweep
remains the safety net, which is exactly the job it was built for.

**3. A stranger gets what a missing id gets.** Only the non-member case moved.
A member of a relationship that has since ended keeps 403, because they
already know the attachment exists and a 404 would be a lie. The client treats
404/410 as "expired" and 403 as a generic failure, and a non-member never
legitimately asks, so no real user sees a different behaviour.

**4. The label comes from the file** (`videoMimeFor`): what the picker reported
if it is a `video/*` type, then the extension, then `video/mp4`. It does not
inspect the codec, so HEVC inside either container is still not detected.

**5. Progress is a side channel, not a state.** `UploadProgress` is a small
in-memory notifier owned by `ChatRepository` and read through
`ChatAttachmentProvider`. It is deliberately not a column or an
`AttachmentUploadStatus`: the outbox status is durable and read by raw SQL
(§5), and a percentage that is stale the instant the app is killed does not
belong in it. Listeners hear of a change only when the fraction moves by 2%,
because a 16 MB upload reports thousands of callbacks and each notification
rebuilds every bubble listening to the provider. It is cleared on both the
success and the failure path, so a retry does not start from a ring that
claims to be half full. Photos, videos and voice notes draw the filling ring;
a document's subtitle still just says "Uploading".

**6. The window is asked for, not copied.** `ChatAttachmentProvider` takes the
retention as a function, and `ChatProvider` now treats a changed
`retentionDays` as a changed capability. Without that second half the first
would be inert: the provider would ask, and be told the old number, because
the capabilities refresh decided nothing had changed whenever the byte caps
matched.

**7 and 8** are one line each.

### The general lesson

Five of these eight are the same mistake: **a value or behaviour that is only
wrong at a size, a time or a caller nobody has used yet** (65,000 objects, an
account deleted, a guessed id, an iPhone, a retention change). A passing suite
shows that the cases someone thought of work. The cheap way to find the rest is
to read the code asking "what is the largest, the oldest, the most hostile
thing that can reach this?" before building on it, which is how these were
found: not by a failing test, but by needing to trust the store with something
new.

Two things were found in passing and left alone, because they are not in this
feature's blast radius: build output (`FitTracker.Api/obj/...`, nine files) is
tracked in git, so every build dirties the working tree; and
`chat_image_viewer.dart` shows `SingleActivator` from `flutter/services.dart`,
which the Flutter version used to check this change reports as undefined.

