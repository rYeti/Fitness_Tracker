# Upload paths: what a presigned PUT leaves open

Three features put bytes in the one attachment bucket through presigned PUT
URLs: chat attachments (`chat/`), trainer demo videos (`exercise-media/`) and
progress photos (`progress/`). A security audit read the three upload paths side
by side and found five ways the bucket could be filled, or a checked object
swapped, without anything noticing. Every one of them was a consequence of the
same two facts, which the three feature documents each state and then design
around separately:

1. **A presigned PUT cannot bind a size.** R2 has no presigned POST, and a POST
   policy is the only S3 mechanism that signs `content-length-range`
   (`docs/chat-attachments.md` §9). A URL accepts whatever the holder sends, up
   to S3's 5 GB single-PUT ceiling.
2. **A presigned PUT cannot be revoked.** It is valid until it expires
   (`Attachments:UploadUrlSeconds`, ten minutes), whatever the server decides in
   the meantime. A check made on the object at time *t* says nothing about the
   object at *t* + 1 second if a URL for its key is still alive.

This document is about the five findings, the one shared change that handles
most of them (a bucket listing that reports length and age, read by the weekly
reconciliation), and what was deliberately left for an owner decision.

---

## 1. The findings

| Lead | What was possible | How it was shown |
| --- | --- | --- |
| L14 | A trainee could mint new PUT URLs for a progress photo **after** it was recorded, and replace either object with anything. The size check lives only in the create, so a 50 MB "thumbnail" was then served to their trainer's grid, which loads up to 200. | After `CreateAsync`, `MintUploadAsync` for the same id answered `Ok` with two URLs. |
| L15 | A trainer's demo-video PUT URL stays valid for up to ten minutes after `ConfirmAsync` measured the object. A second PUT replaced the live video, and every client was then handed a URL to it. | Seed 1 MB, confirm, seed 50 MB: `GetUrlAsync` for an Active client answered `Ok`. |
| L16 | When account deletion's prefix cleanup failed (bucket down), the user's progress photos stayed in the bucket for ever: the cascade removed the rows, the reaper never listed `progress/`, and the code said so in a `shortcut:` comment. | Objects under a vanished user's prefix survived `RunOrphanSweepAsync` and `RunReconciliationAsync`. |
| L17 | The progress mint handed out unlimited URLs with no row behind them. An object uploaded and never created stayed until the account was deleted. | Same test: a 50 MB object with no row survived both passes. |
| L18 | Chat's mint had no per-user limit, and an object longer than its declared length survived until someone downloaded it (the only place the length was re-read). | 500 mints for one pair were all `Ok`; a 5 GB committed object survived both passes. |

All five reproduced as described; none was disproved. Every test that showed
them had passed against a suite of more than 700 green tests, and the reason is
worth naming: each feature's tests check that its own gate refuses what reaches
the gate. None of them asks what happens to the object *after* the gate, through
a URL the gate does not know is still alive, because nothing in the type system
connects "a URL was minted for key K" to "K was later checked".

## 2. The shared change: the listing tells the reaper what it needs

The weekly reconciliation (`ChatAttachmentReaper.RunReconciliationAsync`) was
already the one mechanism that looks at the bucket as it really is rather than
at the rows that claim to describe it. What it could not do was judge an object
it had no row for, because `IChatAttachmentStore.ListKeysAsync` returned bare
strings. `docs/trainer-progress-photos.md` §7 named exactly that as the reason
there was no orphan sweep for photos: "a sweep that lists `progress/` would need
an age, which `ListKeysAsync` does not return".

But `ListObjectsV2` *does* return each object's size and last-modified time, in
the same response, at no extra cost. So the interface method is now
`ListObjectsAsync(prefix)` returning `StoredObject(Key, Length, LastModified)`,
implemented by all three stores (R2 from the listing, local disk from
`FileInfo`, the disabled store throwing as before). That one widening is what
lets each prefix be judged by its own rule:

| Prefix | Deleted by the weekly reconciliation |
| --- | --- |
| `chat/` | no row (as before), **or longer than the row's `DeclaredByteLength`** |
| `exercise-media/` | no row (as before) |
| `progress/` | **no row and older than 24 h**; **or written more than a minute after its row was created** (both objects and the row go) |

The reconciliation's callback per prefix changed shape from "which of these keys
do you know" to "which of these objects should go", and each table answers it in
chunks of 1,000 keys, for the Postgres parameter-limit reason in
`docs/chat-attachments.md` §18 #1.

### Why progress photos are judged by age, and chat is not

Chat and demo videos write their row at mint, so an object with no row is
already an orphan. A progress photo has no row until its create, which comes
after the PUTs. A reconciliation that deleted every rowless `progress/` object
would race every upload in flight. The age is the answer to "is this upload
still happening?": upload and create are minutes apart, so a day's grace
(`ChatAttachmentReaper.ProgressOrphanGrace`) never touches a real one. That
single rule covers L16 (the account is gone, so its rows are gone) and L17 (the
create never came) with no retry queue and no new table.

### Why "written after the create" and not "over the cap"

For a recorded photo the reaper had two candidate rules for "this is not the
object the create checked": its length is over the configured cap, or it was
written after the row. The size rule was rejected because it reads today's
configuration against yesterday's uploads. Lowering `Attachments:MaxImageBytes`
would make the next weekly pass delete every older photo above the new number,
which is permanent data loss from a configuration change. The time rule has no
such hazard: an honest object is always written before the create that measured
it. The minute of slack (`ProgressOverwriteSkew`) is clock skew between the
bucket and the API, not a policy.

Chat can use a size rule safely because its row records the declared length per
object; the rule compares an object with its own promise, not with a global cap.

## 3. Closing the URLs that outlive the check

The reconciliation is weekly. The two findings about a *served* object needed
something at the moment of serving or minting.

**L14: a recorded photo gets no new upload URL.** `MintUploadAsync` now answers
`409 photo_already_recorded` for the caller's own recorded id (and
`photo_id_in_use` for someone else's, as before). This removes the
indefinitely repeatable overwrite. The app's retry path re-mints on every
attempt, so the app treats that 409 as "the create landed and its answer was
lost": it skips the PUTs and calls the create, which answers with the row
(`ProgressPhotoRepository.add`). An older build that meets the 409 shows its
"upload failed" tile while the photo is in fact recorded; the next read of the
list shows it, so it costs a confusing tile, never a photo.

What remains is the window the URL itself leaves: a URL minted before the create
still works for up to ten minutes after it. An overwrite in that window is
caught by the reconciliation's "written after the create" rule, so the residual
is at most a week of one oversized object, made by the photo's owner.

Rejected for L14: **a HEAD per object on the list**, as chat does on download.
The list is the console's read path and carries up to 200 photos: 400 Class B
operations and 400 round trips on every console focus, for a case only the
photo's owner can create. Also rejected: **binding `image/jpeg` into the PUT
signature**, which the lead suggested. The shipped app PUTs progress photos as
`application/octet-stream` through `ChatAttachmentTransfer.upload`; a signature
bound to another type refuses every upload from every installed build.

**L15: the demo video's length is read before every URL.** `GetUrlAsync` now
does what chat's `MintDownloadAsync` has always done: `GetObjectLengthAsync`
first, and an object longer than the row's `ByteLength` is never served. It is
deleted with its row, as an oversized upload is at confirm, and the caller is
told `NotFound`, which the app already shows as "couldn't load the video". The
cost is one HEAD per play, which is when a client fetches a URL.

Rejected for L15: **copying the confirmed object to a key no PUT URL was ever
issued for.** That closes the window completely, but it needs a `CopyAsync` on
the store interface for three implementations, makes the live key differ from
the minted one (which every replace, delete and reconciliation path would then
have to know), and puts a server-side copy of up to 40 MB in front of the
confirm. **Lowering the URL lifetime** narrows the window without closing it,
and a trainer uploading 40 MB on a slow connection is the case it would break.

## 4. Chat's per-user quota

`ChatAttachmentService.MintUploadAsync` now refuses a new attachment id with
`429 too_many_pending_attachments` once the caller holds
`MaxPendingPerUploader` (100) uncommitted attachments. Chat writes a row at
mint, so the count is real: it is the number of open upload URLs the user holds,
which is the actual bound on what they can park in the bucket between the mint
and the reaper. A re-mint of an id already counted is never refused (the count
excludes the id being minted), so a device's retry of its own outbox cannot
lock itself out, and committed attachments are messages, not open URLs, so
they do not count. A real device has a handful in flight; the shipped app shows
a 429 as an ordinary failed upload with a retry.

Not done: **a length check at commit** (`SendMessageV2`). It would put an R2
round trip in the hub's send path, the trade `docs/chat-attachments.md` §4 and
§8 already refused once. The reconciliation's declared-length rule and the
download mint's existing check cover the same object without it.

## 5. What is left for an owner decision

- **A real cap on progress-photo mints (L17, partial).** The mint has no row
  behind it, so nothing can count outstanding URLs: a client can mint a thousand
  before uploading anything. The two honest fixes are (a) a pending row at mint,
  as chat and demo videos do, which is a migration, a nullable "recorded" column
  and a filter on every read of the table; or (b) a per-user rate limit on the
  three mint routes, which is a policy in `Program.cs` (not this change's to
  edit). Until one is chosen, a misbehaving client can park objects for up to a
  week plus a day before the reconciliation deletes them.
- **The weekly cadence.** Every rule above runs in the weekly reconciliation, so
  a week is the longest an abusive object survives. Listing only `progress/`
  daily would be cheap (one Class A operation per 1,000 objects), but it is a
  cost decision.
- **Signed `Content-Length`.** SigV4 can sign a `content-length` header on a
  presigned PUT, which would bind an exact size where the length is known at
  mint (chat and demo videos, not photos). Whether R2 honours it could not be
  checked here (no requests to real providers), and getting it wrong refuses
  every upload, so it is not attempted.

## 6. How it was checked

`dotnet test FitTracker.Api.Tests`: 779 passed, 0 failed. The five reproducing
tests were written first against the unchanged code and all failed as the leads
predicted; their assertions now live in the feature test files:
`ProgressPhotoTests.ARecordedPhotoGetsNoNewUploadUrl`,
`ExerciseMediaTests.A_live_video_overwritten_past_its_declared_size_after_confirm_is_never_served`,
`ChatAttachmentControllerTests.A_user_holding_the_most_uncommitted_attachments_gets_no_new_upload_url_but_can_re_mint_one`,
and four reconciliation tests in `ChatAttachmentReaperTests` (a recorded photo
and an upload in flight are kept; rowless objects a day old are deleted,
including one under the wrong user's prefix with a real photo's id; an object
written after its create takes its photo with it; a chat object longer than its
declaration is deleted). The test that had pinned "the reconciliation leaves
`progress/` alone" was replaced by the first of those: what it protected (a
photo must not be judged against chat's table) still holds, by construction now
rather than by omission. `LocalDiskChatAttachmentStoreTests` checks the new
listing reports length and a UTC time. On the device,
`progress_photo_repository_test.dart` checks the 409 skips the PUTs and goes to
the create, and that any other refusal still fails; `flutter test
test/progress_photos/` passes (34) and `flutter analyze` is clean on the touched
files. Nothing ran against a real R2 bucket.

## 7. The general lesson

A check on an object is a statement about the object at one moment, and a
presigned URL is a promise about every moment until it expires. Wherever the two
coexist, the check is only as good as the answer to "who can still write here?".
For each blob path ask, in writing: once this object has been checked, which
URLs for its key are still alive, and what reads the object again before it is
served? If the answer is "nothing", the check is a speed bump. The cheapest
place to look again is the one that already lists the bucket, provided it is
given the facts the bucket already knows: its length, and when it was written.
