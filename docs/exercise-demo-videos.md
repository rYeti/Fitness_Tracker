# Trainer demo videos: one table, and a design built around who may ask

> **Note (2026-11-16):** `exercise-demo.spec.ts`, `text-wrap.spec.ts` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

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
| Client playback (Flutter) | §10 | done |
| Caching | §11 | done, except a device run (see §11) |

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

---

## 10. The trainee's side: finding the demo and playing it

A trainee sees a demo in three places: a button on each exercise card of the active
workout (and of a finished session's overview), and a play icon on each row of the
exercise library. All three are one widget, `WatchDemoButton`, and one sheet,
`ExerciseDemoSheet`, over one provider, `ClientDemoProvider`. No new package: the player
is the one §9 built and chat already used.

### Which exercise is this? The device's `serverId`

`GET api/exercise-media/for-me` answers with the *trainee's* exercise ids (§8), and the
device already keeps the server's id for each exercise row as `ExerciseTable.serverId`
(§ "the device mints every row's id", `docs/sync-architecture.md`). So the lookup is
`mediaFor(exercise.serverId)`, with no mapping on the device and no id the trainee was not
handed. Matching on the name would have worked on a seeded database and quietly shown a
trainer's squat on a trainee's own "Back Squat". The library's list model (`Exercise`) has
no `serverId`, so the row is given the table row's, rather than the model gaining a field
that every other caller would then have to fill.

### Not a synced table

The list is one small read the trainee never writes, so it is not a drift table, a feed
area or a tombstone. It is read when a screen that can show a demo opens (the active
workout, the library), at most every ten minutes, and a read made while one is under way
joins it. That is §4's "Relation to sync" decision made concrete, and its cost is stated:
a demo the trainer removes is gone from the trainee's buttons after their next read, not
the instant it happens. The sheet closes that gap itself: a 404 for the address means the
video is gone (replaced, removed, or the relationship ended; the server answers all three
the same, deliberately), so it says so and forces a read of the list, and the button
that led there goes away.

### A failed read changes nothing

When the read fails the provider keeps what it has, shows nothing, and does not start the
ten-minute interval, so the next screen asks again. A button that vanishes in the middle
of a workout because the gym's Wi-Fi dropped is worse than a stale one, and the stale one
fails honestly, inside the sheet, with a Retry. (Until the store arrives in the next
stage, a device that starts offline has no list and so no buttons. That is the gap the
cached list is for.)

### Signing out and signing in clear it

The list is in memory, not in the database that `clearAllUserData` empties, so it needed
its own clearing: in `confirmAndSignOut`, and again at login and register, where the
"different user" backstop exists for sessions that never signed out. The reason is
`docs/sync-account-switch-duplication.md`'s again: the previous account's state under the
next account's token. It is cheap to read again, so login clears it unconditionally rather
than comparing users. `clear()` also bumps a generation, so a read that was already in
flight for the old account is dropped when it lands instead of filling the new account's
list.

### The sheet, and an address that expires

The sheet asks for a presigned address when it opens (15 minutes, §8) and plays that. A
sheet can outlive it, and the player's only report is "I could not open this", so the
first failure asks for a fresh address and tries once more, and only the second failure is
shown. A Retry starts the one extra try over. The web plays the address directly, so the
browser seeks with `Range`; native does the same until the cache stage.

### Where the button goes, and what it must not cost

The active workout's focused view is the screen the layout test guards: weight and reps
above the action panel on a 390 × 844 phone. A labelled button of its own row would push
the reps field under it, so there it is the icon alone in the corner of the exercise card
(44 px, with the full sentence as its tooltip and semantic label), and the centred title
takes the room from both sides (48 px) so it never runs under the icon. The overview and
the library have room for a label and use one: "Watch demo · 18 s". Without a demo, or
without the provider, the widget builds nothing at all, and a test pins that the screen is
then exactly what it was.

> **The general lesson.** An identifier that crosses a boundary should be looked up by the
> id the other side already assigned, never reconstructed from something that merely looks
> alike. And a cache with no owner for its lifetime (this one is in memory, so no database
> wipe reaches it) needs every event that changes whose data it holds listed by hand:
> sign-out, sign-in and register, plus the in-flight read that outlives them.

### What was and was not checked

Unit tests cover the provider (throttling, joining, failure, clear, a read dropped across
an account change), the sheet (every state, the one fresh address, German), the button
(hidden, sized, named), the active workout (the icon's place, the layout still holding,
the title clear of it, the overview, no provider) and the library. Each rule was broken on
purpose and a test failed: the stale read landing, a failure starting the interval, the
fresh address retried forever, the gone-demo not refreshing the list, no throttle.

**The trainee's browser pass** (`e2e/tests/exercise-demo.spec.ts`, "a trainee watches
their trainer's demo", 390 px) signs in as a trainee against the real API, Postgres and
local store, with a demo the trainer attached through the API, and checks: the icon is in
the workout card's corner at 44 px with weight and reps still above the action panel; the
sheet shows the cues under "From your coach"; the `<video>` is ready, 320 px wide, longer
than 2 s and muted; the store answered with a `206` (so it can be seeked); and, after the
trainer removes the demo, reopening says "This demo is no longer available" and the icon
goes. Two things only the browser showed, both about the test and not the app:

* the nav tab is "Gym", not "Training" (that name is the German test's), and
* `document.querySelector('video')` finds nothing in the sheet: media_kit's `Video` widget
  puts its `<video>` in a platform view's shadow root. The trainer test found one only
  because its *probe* player is a bare element in the document. `page.locator('video')`
  pierces shadow roots; `querySelector` does not. A check that reads "no video" from the
  wrong tree passes the app and fails the test, which is the cheap direction to be wrong in.

Also learned: Escape does not dismiss a modal sheet in Flutter web under Playwright
(keyboard focus is not in the app); tapping the barrier does.

**Not checked:** the sign-out, login and register clears are not under a widget test: those
screens carry a database, a keychain and a push service, and the clear itself is a call to
a method that is tested.

---

## 11. Keeping the videos on the device

Until now every watch streamed the video again. A trainee in a gym basement with one bar
of signal wants the squat demo to be there, and a trainee on a metered plan does not want
40 MB fetched without being asked. The owner chose: **download ahead only on Wi-Fi or
ethernet; on mobile data, only what is actually watched.** That needed one new package,
`connectivity_plus`, because nothing already installed can tell Wi-Fi from mobile data
(Dio, path_provider and media_kit do not expose the network type). Only
`checkConnectivity()` is used. On Android it adds `ACCESS_NETWORK_STATE`, a normal
permission that asks the user nothing and implies no `<uses-feature>`; the merged manifest
has not been checked against Play's device filter here (no Android build in this
environment), which `docs/chat-attachments.md` §14 says to do before a release.

### What was kept small, and what it cost

The rule was to build only what that requirement needs, and each cut has a stated limit.

* **One class, `ExerciseDemoStore`**, over the file helpers chat already has
  (`chat_attachment_file.dart`: write, read, delete, delete a directory), rather than a
  drift table (the list is not a synced root, §10) or a new file layer. Native only; on the
  web every method is a no-op, as chat's permanent store is.
* **The index is the commit.** A video counts as stored only once `index.json` says so, and
  the index is written after the bytes. A download that dies half-way leaves a file nobody
  can reach, so there is no `.part` file and no rename: the thing a rename would protect
  against is already protected by the order of two writes. The price is an orphaned
  half-file for a video that is then removed, which lingers until sign-out
  (`shortcut:` in the class comment).
* **Whole file in memory.** The existing `ChatAttachmentTransfer.download` returns bytes,
  and the server caps a demo at 40 MB, so a streaming `downloadToFile` was not added. Revisit
  if the cap rises.
* **The cache key is the media id**, which never changes (a replacement is a new id), so
  there is no invalidation, only pruning: each successful read of the list deletes the
  stored videos it no longer names (replaced, removed, or the trainer is no longer theirs).
* **The list is saved with the videos** in the same index, so a phone that starts offline
  has its buttons (`restore()`), and shows nothing it was not given.

### Not built, on purpose

Prefetch also on app resume for "the next scheduled workout" was in the plan and is not
here: it needs a lookup of that workout from the schedule, for a gain the trainee mostly
gets anyway, because the list is read and the workout's demos are fetched the moment a
workout opens. A dedicated "Not downloaded yet, connect to load it" message is not here
either: an offline trainee with nothing stored gets the sheet's ordinary "Couldn't load the
video, check your connection" with a Retry, which says the same thing.

### The rules that are easy to break

1. **Ask the network again before every download.** A phone leaves Wi-Fi in the middle of a
   queue, and checking once at the start would spend mobile data on the second video.
   `prefetch` asks before each one, stops at the first "no", and keeps what arrived.
2. **Sign-in and sign-out are different clears.** Signing out wipes the videos (they are the
   previous account's trainer's content, and a library of someone's coaching material should
   not outlive their session, the same argument as `AttachmentStore().clearAll()` for chat).
   Signing in only forgets the *list*: a video costs a download, the next read prunes any
   that is not the new account's, and a trainee who re-signs in after an expired session
   does not re-download everything.
3. **A download that outlives its account does not land.** `clear` bumps a generation that
   `prefetch` compares before writing, and `saveList` compares it too, so a response that
   arrives after a sign-out never writes into the next account's folder.
4. **A stored file the player cannot open is not retried; the address is.** The sheet looks
   in the store only on its first try. A corrupt or truncated file therefore costs one failed
   open and then streams, instead of failing the same way every time.
5. **Offline, a stored video asks for nothing.** The sheet plays the stored file before it
   asks the server for an address, so it works with no network at all. The cost: a demo the
   trainer removed stays playable from the device until the next successful read of the list
   prunes it, which is the same staleness §10 accepts for the buttons.

> **The general lesson.** When a requirement says "only on Wi-Fi", the rule is a property of
> every single transfer, not of the feature: a check made once at the start of a queue is
> a check about the past. And a cache that holds another person's content needs its
> lifetime written down per event (sign-out, sign-in, a download still in flight), because
> none of the three is the one you were thinking about when you wrote it.

### What was and was not checked

Unit tests cover the store (round trip, restart, pruning, clear both ways, a corrupt index,
no storage, a hostile id), the provider (restore, Wi-Fi, mobile data, leaving Wi-Fi
mid-queue, a failed download, two calls at once, a sign-out mid-download, no store) and the
sheet (a stored file plays with no network call, and falls back to the address). Each rule
was broken on purpose and a test failed: ignoring the network, no pruning, sign-in wiping,
the sheet ignoring the store, a download landing after sign-out.

**Not checked:** a real phone. `connectivity_plus` reports what the OS says; whether
"Wi-Fi" on a hotspot a phone is tethered to counts as unmetered is the OS's answer and not
this code's. The web bundle compiles with this change and the §10 browser pass ran against it (the
store and the connectivity check are inert on the web, so it plays the presigned address
directly, as §10 describes).

---

## 12. What review of the pull request found

Ten findings, nine of them real, each a case where every test was green because the
test and the code shared an assumption. One was answered rather than changed.

| Finding | Why nothing caught it | Fix |
|---|---|---|
| A desktop `.mkv`, `.avi` or `.webm` was declared `video/mp4` and sailed through the "MP4 or MOV only" check | The picker reused chat's `videoMimeFor`, whose fallback to MP4 is right for ciphertext and wrong for a file a trainee must play. No test picked a third container | `demoVideoMime`: the two containers by name, anything else empty, which the check refuses. Chat's helper is untouched |
| A clip from the app's own 30 s camera cap could come out at 30 030 ms and be refused as too long | The limit tests used exact values, never what a recorder produces | 500 ms of leeway on both sides (`durationLeewayMs`, `DurationLeewayMs`) |
| A Free trainer who opened the builder directly saw "Add" instead of the locked button | Only the dashboard loaded the plan, and the tests loaded it before pumping | The builder loads it too when it has not been |
| A failed first load hid the demo feature for the session with no hint | `loadFailed` existed and nothing read it | A 44 px retry in the button's place, only while never loaded and failed |
| The store's index read could be overtaken by a second call, which saw an empty store and was then overwritten | `_loaded = true` was set before the read finished; tests only ever called one method at a time | One shared read future that every caller awaits |
| Adding or removing an exercise mid-workout stopped the remaining demo downloads | `prefetch`'s catch-all swallowed the `ConcurrentModificationError` of a lazy `map` over a list the screen mutates | `.toList()` at the call site |
| Login and register skipped push registration if the screen went away mid-await | My early `return` sat in front of the existing registration | The clear moved after it |
| Cues counted in UTF-16 units by the server, characters by the field and the column | Every test used ASCII | The server counts code points, as `varchar(500)` does |
| The "not included" icon at half opacity was too faint | A copied style | `onSurfaceVariant`, as this repo's rule says |

**Answered, not changed: `id_in_use` is a 409, not a 404.** The reviewer is right that it
confirms an id is taken. But a minted id that is *free* is answered 200, so answering the
taken one 404 would not hide anything: the two would still differ. Client-minted ids make
that inherent (chat's mint has it too), and the id is a random UUID the caller would have to
already hold to probe. The path that matters, a stranger reading someone's video, is 404 for
everyone and is tested.

**Left as it was: a cues message for "too long".** After the code-point count a mismatch
needs text of 70 or more joined emoji sequences, and a new string in two languages for it
costs more than it saves.

> **The general lesson.** Every one of these passed because the tests exercised the shape
> the author had in mind: ASCII, one call at a time, an exact limit, a plan loaded first, a
> list nobody mutates. Review found them by asking what a different caller does. When a test
> fixture sets something up that the real path does not (the plan already loaded, the store
> already read), the test is checking the fixture.


---

## 13. The set view's pill: a button nobody found

A request came in to let a client "see their trainer's exercise videos in the active
workout". §10 had shipped exactly that. The request was really a report that nobody
had found the button: in the set view it was a bare 44 px play icon, white on the orange
exercise card, in a corner, with its label only in the tooltip and for screen readers. In
the overview and the library it already said "Watch demo · 18 s". So the change is to how
the button looks, not to who can see a demo or how one is found.

**What changed.** `WatchDemoButton(compact: true)`
(`lib/feature/exercise_demo/presentation/widgets/exercise_demo_sheet.dart`) is now a 44 px
`TextButton.icon`: the same icon plus one word, `demoShort` ("Demo", the same word in both
languages, so it can't be the label that wraps). The tooltip and the semantic label stay the
full sentence with the length ("Watch demo for Back Squat · 18 s"), so a screen reader hears
what it heard before.

**Where it sits, and the layout it replaced.** The plan was to keep §10's arrangement: the
button in the card's top corner, with the centred exercise name giving up the button's width
on *both* sides so the name stays centred and never runs under it. With a label the button is
about 84 px wide, so the name lost 96 px a side. Rendered at 360 px in German, "Einarmiger
Handgelenkcurl im Obergriff im Sitzen" broke mid-word ("Einarmi / ger Han / dgelenk…") into
a column a few words wide, and the description below was squeezed into the same column. At
48 px a side the old icon had done the same to long names, just less often.

So the pill now gets a band of its own: when there is a demo, the card's top padding is 44 px
instead of 16 (`_buildSetFocusedView` in `active_workout_view.dart`), the pill sits in that
band's corner, and the name and description keep the card's full width. That costs 28 px of
height and nothing else. §10 ruled out "a labelled button of its own row" because a full row
under the name pushed the reps field under the action panel; the band is that row's cheaper
version, and it was checked the same way. With "Back Squat" at 390 × 844, weight and reps sit
well above the action panel, 28 px lower than without a demo. Without a demo the card is
exactly as it was.

**How it was checked.** By looking, which is how `docs/testing-guidelines.md` says layout is
checked: the real `ActiveWorkoutScreen` rendered with a demo through the existing workout
harness, with the app's fonts loaded, to PNGs at 360 px in English and German and at
390 × 844, with a long name and with "Back Squat", plus a German card with its description
expanded. The renders weren't committed. The existing demo and gym tests (153) still pass;
none of them pinned the icon's shape.

> **The general lesson.** When a feature that exists gets requested, treat the request as a
> bug report about discoverability before building anything. And reserving space
> symmetrically to keep something centred costs twice the space; on a narrow screen, a
> little height is cheaper than half the width.
