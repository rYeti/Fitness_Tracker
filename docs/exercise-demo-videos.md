# Trainer demo videos: one table, and a design built around who may ask

A trainer can attach their own demonstration video to an exercise, and their
Active clients see it where they train that exercise. ForgeForm may not
license a third-party video library, and coaches prefer their own cues anyway.

This document is written in stages, one per commit, because the design
decisions come before the code and the rules the code must meet are easier to
check against a written contract than against a diff. This first stage covers
the **reasoning and the schema**. Each later stage appends its own section.

| Stage | Commit | Status |
|---|---|---|
| Existing defects fixed first | `docs/chat-attachments.md` §18 | done |
| Data model and migration | this document §1–§5 | done |
| Authorization and endpoints | §8 | done |
| Trainer upload (Flutter) | §9 | done |
| Client playback (Flutter) | §10 | to come |
| Caching | §11 | to come |

It assumes `docs/chat-attachments.md`. The store, the presigned-URL mechanics
and the reaper are all reused and none of them is re-explained here.

---

## 1. What the existing attachment code is, and is not

The chat attachment code looks like the obvious thing to reuse, and most of it
is. Reading it for this feature turned up what carries over and what does not:

| Carries over unchanged | Does not carry over |
|---|---|
| `IChatAttachmentStore`: R2, local-disk and disabled implementations, behind one switch in `Program.cs` | End-to-end encryption of the whole file |
| Presigned PUT and GET. Presigning is an offline computation (`docs/chat-attachments.md` §6) | Authorization scoped to one `TrainerClient` pair |
| The reaper's shape: an hourly sweep and a weekly reconciliation | The `chat/` prefix, and the 45-day lifecycle rule that applies to it |
| The bare-`Dio` transfer on the client | Commit-on-send, which exists for an offline message outbox |
| Server-derived object keys; client-minted ids | One `Content-Type` for everything (`application/octet-stream`) |

The encryption is the decisive difference. Chat bytes are AES-GCM ciphertext
under a per-file key that travels inside an encrypted message. That is right
for two people talking privately and wrong here, for three reasons that each
stand on their own:

- A demo goes to every client of a trainer, so there is no message to carry a
  key, and inventing a key-distribution scheme for instructional content is a
  large cost for no privacy anyone asked for.
- A whole-file AES-GCM blob cannot be streamed or seeked. A client would have
  to download and decrypt all of it before the first frame, which is what chat
  does and what a looping demo should not.
- A browser `<video>` needs the object to be a real MP4 with a real
  `Content-Type`, served with `Range` support. R2's presigned GET already
  honours `Range`; the bytes just have to be plaintext.

So the demo's bytes are stored as plaintext under their own prefix,
`exercise-media/`, in the same bucket. R2 encrypts at rest, and what protects
a demo is the check made before any URL is minted, not secrecy of the bytes.
That makes the **authorization check the whole security model**, which is why
the design below spends more words on who may ask than on what is stored.

## 2. Whose video is it? Identity is `(trainer, exercise)`

Exercises are not all the same kind of thing, and the video has to be
filed under something every kind has.

- A **built-in** exercise is one global row (`Exercise.UserId == null`). Every
  user's workouts refer to the same id. A column on that row would be every
  trainer's video at once, so the video cannot live on `Exercise`.
- A **trainer's own** exercise belongs to the trainer. When it is prescribed
  to a client, the server *copies* it into the client's library
  (`ExerciseService.CopyExerciseAsync`) with `SourceExerciseId` pointing back at
  the original, so that the client's app can resolve it after the relationship
  ends (`docs/trainer-workout-builder.md` §2a). That link never reaches the
  device.

So the row is keyed by **(trainer, exercise)**, where the exercise is a
built-in or one of the trainer's own. When a *client* asks, the server does the
translation, not the client: a built-in id passes through, and the client's
copy of a trainer exercise maps back through `SourceExerciseId`. A previous
trainer's copy points at that trainer's exercise, so it never matches the new
trainer's media. The client names neither a trainer nor a media id it was not
handed, which is what closes off asking for someone else's.

`ExerciseId` has **no foreign key**, for the reason `WorkoutExercise.ExerciseId`
has none: exercises can be seeded outside EF, and the column must be able to
hold an id this database has no row for. The cost is that nothing stops a
dangling id, so the code that deletes a trainer's exercise also deletes its
media. A test pins that the column accepts an unknown id, so the choice cannot
be quietly reversed.

## 3. One video per exercise

A trainer attaches one video, not several. A coach's demo is one clip of two or
three reps, and a front and a side angle can be cut into one 30-second video.
One video keeps the trainer's screen to Attach, Replace and Remove, keeps the
client's to one button, and bounds both storage and what a client downloads.

The decision is cheap to reverse: several angles would be an `Angle` column and
a wider unique index. Nothing here makes that harder.

## 4. The row, and the index that does the work

`TrainerExerciseMedia` holds metadata only; the bytes are in the bucket.

| Column | Why it is there |
|---|---|
| `Id` | Client-minted, so a mint whose answer was lost is retried onto the same row rather than orphaning a blob (the reason `ChatAttachment.Id` is client-minted) |
| `TrainerId` | The owner. Cascade-deleted with the account |
| `ExerciseId` | See §2 |
| `ObjectKey` | Server-derived `exercise-media/{trainerId:N}/{id:N}`, never taken from a request: a client-chosen key is a path traversal and a cross-tenant overwrite in one field. Unique |
| `ContentType` | `video/mp4` or `video/quicktime`, bound into the presigned upload so the stored object carries it |
| `ByteLength` | Declared at mint, checked against the stored object at confirm |
| `DurationMs`, `Width`, `Height` | Declared by the client from its own preview player. The server never opens the file; the width and height give a placeholder its aspect ratio |
| `Cues` | Up to 500 characters shown under the video |
| `ConfirmedAt` | Null while the upload is pending |

The interesting column is `ConfirmedAt`, and the interesting object is the
index on `(TrainerId, ExerciseId)`:

```sql
CREATE UNIQUE INDEX "IX_TrainerExerciseMedia_TrainerId_ExerciseId"
  ON "TrainerExerciseMedia" ("TrainerId", "ExerciseId")
  WHERE "ConfirmedAt" IS NOT NULL;
```

It is unique, but only over **confirmed** rows. Replacing a video is two
steps, and the schema has to allow the state in the middle of them:

1. The trainer uploads the new file. That is a second row for the same pair,
   not yet confirmed, sitting beside the live one.
2. When the new bytes are verified, one transaction deletes the old row and
   confirms the new one. The old blob is deleted after the commit.

A plain unique index would make step 1 impossible, which would push the
replacement into "delete the old video first, then upload", and a failed upload
would then leave the trainer with no video and clients with a gap. With the
filtered index, a half-finished or failed replacement is only an unconfirmed
row for the reaper to collect, and the live video is untouched throughout.

The index is also the only thing that makes "one live video" true when two
requests race. A check in code ("is there already one?") is a read followed by
a write, and two requests can both pass it. So it is tested as a database rule:
`TrainerExerciseMediaModelTests` tries to confirm a second video for one pair
and expects the database to refuse.

`ConfirmedAt` also does a second job: **an unconfirmed row is the owner's alone.**
Nothing but the owner is ever shown or handed a URL for one, so a trainer's
half-uploaded file is never visible to a client, however the request is made.

## 5. Decisions that are not obvious from the schema

**Only paid tiers can attach a video.** The rule is the existing
`TrainerLicence.GrantsPro` (`Tier != Free && IsEntitled`), reused rather than
restated, so there is exactly one definition of "paid and current". A Free
trainer sees the button locked, with a line on the plan screen saying demo
videos come with the paid tiers.

**A lapsed trainer is read-only, and nothing is ever deleted.** Every write,
delete included, returns 402 through the existing `RequireEntitledLicenceFilter`.
Reads stay open, so a client keeps watching the demos they were already given.
This differs on purpose from `DELETE nutrition-targets`, the one console write
that stays open to a lapsed trainer: releasing a client from targets protects
the client, whereas removing a video protects no one, and "read-only like the
rest of the console" is the rule the owner asked for.

**No transcoding in v1.** Compressing the bytes is useless (H.264 and HEVC are
already compressed and a gzipped MP4 is no smaller). Re-encoding on the phone
needs a new package, and the candidates are poor: `ffmpeg_kit` was retired
upstream in 2025 and `video_compress` is mobile-only, while trainers mostly
upload from the web console. Server-side transcoding would give a verified
duration, a poster frame and HEVC normalised for every browser, but it is a
processing pipeline and a "processing" state, and that is a separate decision.
Instead the limits are strict (30 seconds, 40 MB) and a clip over them is
refused with a message that says how to re-export it. Nothing in the schema
blocks adding the pipeline later: confirm is where it would be enqueued.

**The metadata is declared, not verified.** Duration, width and height come
from the client. The size is verified against the stored object at confirm, but
the server does not open the file, so a modified client can lie about the other
three. That costs a wrong placeholder or a cap the client ignored, never access
to anything, and it is stated here rather than discovered.

## 6. The rules the next commits must meet

These are the authorization contract. They are written before the endpoints so
the endpoints can be checked against them, and each becomes a named test.

1. **Only the owning trainer uploads, replaces or deletes.** Every owner-only
   action loads the row by *both* its id and `TrainerId == caller`, so another
   trainer's id is simply not found.
2. **A client sees a video only through their one Active trainer.** The caller's
   relationship is read from the server, never named by the request.
3. **Anyone else gets 404, never 403.** A stranger, a pending invitee, a revoked
   client, another trainer's client and an id that does not exist all receive the
   same answer, so a guessed id says nothing. (Chat's download mint answered 403
   to a stranger and was fixed for exactly this reason: `docs/chat-attachments.md` §18.)
4. **No URL is permanent.** Each is minted per request and lives 15 minutes
   (10 minutes to upload).
5. **The relationship ending removes access at once.** Access is checked on
   every request, not cached, so the next ask after a removal is a 404.
6. **Deleting the trainer's account deletes their blobs.** The keys are read
   before the cascade deletes the rows, for the reason in `docs/chat-attachments.md` §18.

## 7. What the first stage's tests could not show

The schema tests run on SQLite, where the filtered unique index behaves as it
does on Postgres, but SQLite is not Postgres. The migration was generated with
`dotnet ef`, and its SQL was read, not run: the index is the partial unique
index above and the foreign key cascades. (The second stage ran it: see §8.)

> **The general lesson.** When a design says "at most one", ask what state the
> data is in *during* the change that keeps it at one. A rule that only holds
> before and after a replacement forces the replacement to be destructive, and
> the schema should be shaped around the middle of the operation, not the two
> ends of it.

---

## 8. Authorization and endpoints, as built

`ExerciseMediaController` (`api/exercise-media`) over `ExerciseMediaService`. Every
action decides for itself who may ask; the controller only maps outcomes to status codes.

| Endpoint | Who | What it answers |
|---|---|---|
| `GET capabilities` | anyone signed in | `{enabled, maxBytes, maxDurationSeconds, contentTypes}` |
| `GET mine` | a trainer | their own confirmed videos. Open to a lapsed trainer |
| `GET for-me` | a client | their one Active trainer's videos, filed under the *client's* exercise ids |
| `POST` (mint) | a paid, current trainer | a presigned PUT bound to the content type, 10 minutes |
| `POST {id}/confirm` | the owner, paid and current | verifies the stored object, then makes it the live video |
| `PUT {id}/cues` | the owner, paid and current | |
| `DELETE {id}` | the owner, paid and current | |
| `GET {id}/url` | the owner, or an Active client of the owner (confirmed videos only) | a presigned GET, 15 minutes. Anyone else: 404 |

The four write actions carry `RequireEntitledLicenceFilter`. A reflection test
asserts exactly that set: the four writes have it and the four reads do not, so a
write added later without it fails a test rather than silently being open to a
lapsed licence.

### What the rules look like in code

**404, never 403.** `GetUrlAsync` answers a stranger, another trainer, another
trainer's client, a revoked client, a pending invitee and an unconfirmed video
with the same `NotFound` it gives an id that does not exist, and a test compares
the two *results* for equality for each caller, not just their status. The comparison is the
test: a 403 and a 404 are each reasonable alone, and the leak is in the difference.

**Owner checks load by both keys.** `FindOwnedAsync(id, trainerId)` is the only way
a write finds a row, so another trainer's id is simply absent and there is no
"load it, then check the owner" step to forget.

**Paid-and-current is one definition.** `CheckMayWriteAsync` asks
`TrainerLicence.GrantsPro` and only then explains a refusal: a Free tier is
`paid_plan_required` (403), any other tier that is not entitled is `licence_lapsed`
(402). The service checks even though the filter already does, so the rule holds
for any caller that is not an HTTP request, and a forgotten filter is not the only
thing between a lapsed trainer and a write.

**A user with no licence gets the filter's 402, not a 403.** Over HTTP the filter
runs first and answers 402 `licence_lapsed` for anyone without a licence. That is
what every other console write does, and it is the existing behaviour, so it was
kept rather than special-cased; the service's own `not_a_trainer` is what a caller
sees only when the service is used without the filter.

**Confirm swaps in two statements in one transaction.** `ConfirmAsync` deletes the
replaced row, saves, then confirms the new one, instead of leaving one `SaveChanges`
to order a delete and an update. Whether a batch applies the delete first is the
provider's call, and the filtered unique index would reject the wrong order. The
old blob is deleted after the commit, so a failure there leaves an orphan the
weekly reconciliation collects, never a gap a client could see.

**The store grew one optional parameter.** `CreateUploadUrl(key, ttl, contentType)`
binds the content type into the signature, so the stored object carries it and a
browser will play what it downloads. Chat passes nothing and its signature is
unchanged: a test pins that its URL signs no content type. The download URL signs
only `host`, which is what lets a browser add a `Range` header, and a test pins that
too, because losing it would break seeking without breaking anything else.

### Lifecycle, wired

| Event | Where |
|---|---|
| Replace | `ConfirmAsync`, above |
| Remove | `DeleteAsync`: row, then blob |
| Abandoned upload | `ChatAttachmentReaper` sweep, rows still unconfirmed after 24 hours |
| Orphaned blob | the reaper's weekly reconciliation now lists `exercise-media/` as well as `chat/`, against each table's own keys |
| Trainer deletes an exercise | `ExerciseController.DeleteExercise` removes the trainer's videos for it |
| Trainer deletes their account | `AuthService.DeleteAccountAsync` reads the keys before the cascade, deletes the blobs after |
| Client removed, or accepts another trainer | nothing to do: access is read live on every request |

The reaper was extended rather than duplicated, and each prefix is reconciled
against its own table. A test seeds one chat blob and one demo blob and asserts
neither sweep touches the other's, because the easy mistake is a reconciliation
that treats everything it cannot find in *its* table as an orphan.

`ClientExerciseOptionDto.MediaExerciseId` tells the console where a demo for each
exercise is filed: the exercise itself for a built-in or the trainer's own, the
trainer's *original* for the client's copy of it, and nothing for a client's own
exercise or a copy of someone else's. The console never sees `SourceExerciseId`.

### How this was checked, and what that did and did not show

The new authorization tests (36 in `ExerciseMediaTests`) passed the first time they
ran. That proves little on its own, because a test that never fails is also what a
test that tests nothing looks like. So four of the rules were broken on purpose and
each was confirmed to fail a test: the client check removed from the URL,
`FindOwnedAsync` made to ignore the trainer, the client's copies not restricted to
that client, and unconfirmed videos made visible to clients.

The unit tests call services directly, so they skip routing, authorization,
filters and JSON, which is the boundary where all three of chat's browser-found bugs
lived (`docs/chat-attachments.md` §15). So the same rules were then driven over real
HTTP against the real API and a real Postgres, with the local store: 49 checks,
covering the rules above plus a real `Range: bytes=0-99` answered with a 206 and
the right bytes, a seek into the middle, a tampered URL refused, a replacement, a
lapse, a removed client turned away at once, and an account deletion that left no
row or file. It also ran this migration on Postgres for the first time.

It is a manual script, not part of CI, and two things are therefore still
unproven. R2 itself was not exercised: the local store stands in for it, serves
`application/octet-stream`, and does not enforce the signed content type, so that
the real bucket stores a video with `Content-Type: video/mp4` is established by the
signature test but not by an upload. And nothing here has run on Cloud Run.

> **The general lesson.** For an authorization rule, the test that matters is the
> one that fails when the rule is removed, and the only way to know you have one is
> to remove the rule. A suite that has only ever passed has not yet shown it can
> fail.

---

## 9. The trainer's side: attach, replace, annotate, remove

Everything a trainer does lives behind one button on an exercise card in the Workout
Builder, and everything under that button is in `lib/feature/exercise_demo/` (models,
API client, picker, probe, player) and `ExerciseDemoProvider` / `ExerciseDemoEditor`
under `trainer_console/`. The flow is the one §8 built the server for: mint, `PUT` the
bytes straight to the store, confirm. This section is about the decisions that are not
visible in that outline, and about the bug a real browser found that no test could.

### The button is where the server says a demo can hang

The builder does not decide for itself whether an exercise may carry a video. The
server tells it, per exercise, in `ClientExerciseOption.mediaExerciseId` (§8): the id
the video is filed under, or null for an exercise the client made, where there is
nowhere to file one. The button is built only for a non-null id, and only once the
trainer's videos have loaded and `capabilities.enabled` is true, so a console against
an API with no store configured shows nothing rather than a button that fails. A
card's `entry.exerciseId` is the *client's* id; for a copy of the trainer's own
exercise it is not the one the video hangs from. Looking the id up through the library
is what keeps the two apart.

The plan decides what the button does, not whether it exists. On a paid plan it opens
the editor; on Free it is shown locked, and its screen-reader label says why; on a
lapsed licence the editor opens read-only (watch, no change), because §8's rule is that
a lapsed trainer keeps what they have. `LicenceScreen` gained a "Demo videos included /
not included" line beside the Pro one. That is the CLAUDE.md rule about premium
features, applied to the trainer plans: a feature invisible to Free and unmentioned
where the upgrade is weighed has no path back to itself. It is *not* on
`PaywallScreen._features()`, which is the trainee's premium list.

### Why the client checks the file, and why it uses a player to do it

The server cannot read a video. It sees a content type the client declared and a byte
count the store reports, and §8 says plainly that duration is declared, not verified.
So the one real check that a file is a video *this* device can play is to play it. The
`DemoVideoProbe` opens the picked file in a media_kit `Player` with no rendered video,
waits up to ten seconds for a duration, waits another two for dimensions, and reports
both. Those become the declared `durationMs`, `width` and `height` at mint, and a file
the player refuses is turned back before a byte is uploaded, with the message that
tells an iPhone user which camera setting to change.

Two choices there were close. A server-side check (parse the container) would be
authoritative about duration and codec and would need an MP4 parser or ffmpeg on the
API, which is the transcoding pipeline §3 declined for v1. And a trainer who picks a
file their own browser cannot play cannot check the result either, so a client-side
probe fails exactly when the trainer would be confused. If dimensions never arrive the
probe declares 16:9 rather than failing, because a missing size costs a placeholder's
shape; a missing duration is a failure, because the cap depends on it.

### The picker is a seam, and so are the probe and the player

`DemoVideoPicker`, `DemoVideoProbe` and the preview builder are interfaces with a
platform implementation and a test fake. A widget test has neither a file dialog nor
the native media library, so without the seams the provider's states (checking,
uploading, failed, populated) could not be reached at all. What the seams cost is that
the platform implementations are untested by those tests; §9's last section says which
of them a real browser did cover.

### A retry keeps its id; a cancel is not a failure

The media id is minted by the client and reused across a retry, which is the whole
point of a client-minted id: a mint whose answer was lost lands on the row it already
created, and the confirm that follows is idempotent. The provider therefore keeps a
`_pendingIds` map per exercise and regenerates only when the server says the id is not
usable (`id_in_use`, `already_confirmed`). One more case is handled in place:
`upload_missing` on confirm means the object never arrived, so the provider sends the
`PUT` once more to the same address and confirms again, rather than starting over.

Cancelling is the trainer's decision, so it ends in the state before the pick, not in
the failed state with a Retry button. A cancelled request surfaces as a `DioException`,
which the catch-all would map to `uploadFailed`; the provider tests
`CancelToken.isCancel` first, and keeps the id so choosing the same file again reuses
the row.

### Cues travel with a replacement

Replacing a video mints a new row (§4), which has no cues. A trainer who typed
"Brace before you descend" does not expect it to vanish because the clip was re-shot,
so the new mint carries the existing cues. Not doing this is the failure no test would
have suggested: the replacement is a success in every way a test can see.

### Two notify-during-build bugs, and why only the real widget tree saw them

`ExerciseDemoProvider.load()` notified listeners synchronously, and the editor calls it
from `initState`. Flutter forbids a `notifyListeners` while a build is in progress, and
the provider tests, which call `load()` from a test body, could never see it. The first
editor widget test did. `TrainerLicenceProvider.load()` had the same shape: `LicenceScreen`
called it from `initState`, harmless while that screen was its only listener, an
assertion once the builder's button also listened. Both now set their flags
synchronously (so the first frame shows the skeleton, not a flash of "trainer access
only") and notify after a microtask, each with a regression test.

> **The general lesson.** "Called from `initState`" is a property of the caller, not of
> the callee, so the callee's own tests cannot find it. Anything that notifies from a
> load method should assume it will be called mid-build.

### What the real browser found

The editor was driven in Chromium against the real API, a real Postgres and the local
store (`e2e/tests/exercise-demo.spec.ts`; preconditions in `e2e/README.md`, "Demo
videos"). It covers attach, a looping muted preview, cues, replace, remove and the
client seeing the result, and in German at 360 px it runs the text-wrap probe over
every label of the editor. It established, rather than assumed:

* media_kit's web probe does report duration and size without a rendered video, and
  `Content-Length` is not a problem for a `Stream` body on the web (Fetch forbids setting
  it, and the transfer sets it only off the web).
* media_kit's web `PlaylistMode.single` loops by reloading the source, so `video.loop`
  is false while it loops. A test that reads the attribute is wrong; the spec watches the
  clip wrap around.
* A web build whose `FORGE_API_URL` has no trailing slash sends no login request at all.
  This is a pre-existing sharp edge, noted in the README, not changed here.

**The bug it found was in the phone layout, and it was mine.** On a phone, a day opens as
a separate page, pushed with `MaterialPageRoute`. A route is built under the navigator,
and the console's providers sit *below* the navigator, inside the shell. The pushed page
could not see `ExerciseDemoProvider` or `TrainerLicenceProvider`, and a button that reads
the first as nullable ("a console without the feature has no button") quietly built
nothing. The desktop layout, where the day is inline, worked; the 390 px widget test
worked because it put the providers *above* the `MaterialApp`, where a pushed route sees
them whether or not anyone carries them over.

Two things fixed it: the push now reads both providers and re-provides them around the
page, and the test now builds the providers where the console does, inside `home`. With
the fix removed, two tests fail; before the test change, none did.

> **The general lesson.** A test harness that is more forgiving than the app is a
> source of false passes that no amount of added assertions repairs. Before trusting a
> widget test about anything that crosses a route, check that it puts shared state in the
> same place the real shell does. And a widget that treats a missing dependency as "feature
> off" turns a wiring mistake into silence; the nullable read was right for a test and
> hid this for as long as nothing looked at a phone.

The same run showed a wrap-probe finding that was not a defect: a paragraph that wraps.
The probe reports every wrapped text; only one inside a control, or one cut off, is a
finding, so the spec filters for those (as `text-wrap.spec.ts` does with `controls`).
The widget tests do not assert German one-line labels at all: the test font is wider
than the real one, and a widget test that fails on a font that ships nowhere is noise.

### What is still unverified

* media_kit on **native** phones: the probe and player were proven in a browser only.
* The image and file pickers on iOS and Android (the web path was driven; the phone
  paths are the platform plugins' behaviour).
* **R2**, again: the local store ignores the signed content type.

> **The general lesson of this stage.** The server's rules were checked by removing them
> (§8). The client's were checked by running them somewhere that does not forgive: a
> browser with the real font, real routes and a real network. The two bugs worth writing
> down here, a notify mid-build and a pushed route that lost its providers, are both
> invisible to a compiler and to a suite built from the same assumptions as the code.

