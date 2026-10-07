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
| Authorization and endpoints | §6 | to come |
| Trainer upload (Flutter) | §7 | to come |
| Client playback (Flutter) | §8 | to come |
| Caching | §9 | to come |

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

## 7. What this stage's tests cannot show

The schema tests run on SQLite, where the filtered unique index behaves as it
does on Postgres, but SQLite is not Postgres. The migration was generated with
`dotnet ef`, and its SQL was read, not run: the index is the partial unique
index above and the foreign key cascades. The first time it runs against a real
Postgres is the first deploy, which is the same position every migration in this
repository is in.

> **The general lesson.** When a design says "at most one", ask what state the
> data is in *during* the change that keeps it at one. A rule that only holds
> before and after a replacement forces the replacement to be destructive, and
> the schema should be shaped around the middle of the operation, not the two
> ends of it.
