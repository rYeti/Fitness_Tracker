# Progress photos

A trainee can add photos of their progress, from the camera or the gallery, and
see them newest first; a trainer sees their client's photos on the client's
Client Detail page. They are free for everyone. Until now the console had a
weight sparkline and (since `docs/trainer-body-measurements.md`) a handful of
tape measures, and a person who is changing shape is the one most likely to say
"look at me" rather than "look at my waist".

The screens are the small part. A photo is a blob, and almost every way a blob
can go wrong is a way the compiler and the tests are not looking: the cap on its
size is not enforceable where the bytes go in, the bucket has rules of its own
that were written for a different feature, the database can forget a row while
the bucket keeps the bytes, and the one platform that needs a string in a
property list simply crashes without it. This document is about those places,
about the decision to keep photos out of the sync engine, and about what the
decisions made on the way cost.

Line references, where there are any, point at the commits that introduce this
document.

---

## 1. What was needed

| Need | Where it lives |
| --- | --- |
| A row per photo, the bytes elsewhere | `ProgressPhoto` (API, migration `AddProgressPhotos`); two objects in the attachment store, `progress/{userId:N}/{photoId:N}` and `…_t` |
| Upload without the bytes passing through the API | `POST api/ProgressPhoto/upload` hands out two presigned PUT URLs; `POST api/ProgressPhoto` records the photo once both objects are there |
| The trainee's grid, viewer, add and delete | `progress_photos_screen.dart`, `progress_photo_viewer.dart`, reached from the weight screen; `ProgressPhotoProvider` |
| The trainer sees them | `GET api/TrainerConsole/{clientId}/photos`; `_ProgressPhotosCard` in Client Detail, and the same viewer without a delete |
| It is the user's data | deleting a photo deletes both objects; deleting the account deletes everything under the user's prefix |
| The platforms | `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` in `ios/Runner/Info.plist` |

It reuses, field for field, things that already existed: `IChatAttachmentStore`
for the bucket (the same configuration, the same local-disk stand-in for the
browser tests), `ClientIds.CreateOrResolveAsync` for an idempotent create,
`ChatAttachmentTransfer` for the PUT, `ImageDownscale` for the pixels,
`PaneReads` for the reads, and the measurements card's shape for the console.

## 2. Not a synced root

The first question is whether a photo belongs in the sync engine
(`docs/sync-architecture.md`), because every other record the trainee creates
does. It does not, and the reason is not effort.

The sync engine moves JSON rows between a drift database and the API, and gives
each row the same life: minted on the device, pushed when dirty, pulled by a
cursor, deleted by a tombstone. A photo is a row plus two blobs, and the blobs
cannot ride that channel. A synced photo would need a second, parallel
machinery for the bytes (a local file store, an upload queue, a retry policy, a
cache that evicts, a download-on-pull rule), and the row would carry a pointer
to bytes that may not be on this device yet. That is what `docs/chat-attachments.md`
had to build for chat, in a thousand lines of document, and chat needed it because
messages must work offline. A progress photo does not: you cannot upload one
without a connection anyway, and nobody opens the photos screen to read it on a
plane.

So the decision was **online only**. The trainee's screen and the console both
read the list from the API every time they open (`GET api/ProgressPhoto`), and
the device keeps nothing. What that buys:

- Nothing in the checklist of `docs/trainer-body-measurements.md` §6 applies:
  no `ISyncRoot`, no tombstone type, no data area, no `SyncChangeInterceptor`
  case, no drift table and no schema bump (so no migration that only runs in
  `onUpgrade`), no trigger, scheduler, dedup, unsynced count or sign-out wipe.
  The fifteen entries of that table, every one of which compiles when forgotten,
  are fifteen places not to forget.
- A photo survives a reinstall, a second device, a new trainer and the web
  without a rule for any of them. There is no "pull skipped a dirty row" because
  there is no row on the device.
- Nothing can wedge the sync. A refused write to a synced table is a dirty row
  that holds back every pull of that table (`docs/mobile-data-usage.md`); a
  refused photo write is a snackbar.

What it costs, plainly: no photos without a connection, and no instant first
paint (a skeleton, then the grid). A photo that fails to upload lives only in
memory on the screen that picked it, so leaving the screen discards it. That
is a smaller promise than the sync engine's, deliberately made small.

Rejected: **a synced root with the blobs fetched lazily.** It is the "right"
local-first answer and it is a feature of its own, which would have been built
to protect an offline use that does not exist.

## 3. The prefix is the lifecycle

`IChatAttachmentStore` is reused as it is, not renamed. It is an interface to a
bucket; the name says what it was first used for, and a rename would touch the
reaper, the stores, the DI line and the tests (eleven files name the interface)
to say a truer thing. A
photo goes in the same bucket under a prefix of its own:

```
progress/{userId:N}/{photoId:N}       the image, at most 1600 px wide
progress/{userId:N}/{photoId:N}_t     its thumbnail, at most 480 px wide
```

The prefix is not cosmetic. It is the only thing that keeps two other mechanisms
off the photos:

- **The bucket's lifecycle rule** (`docs/chat-attachments.md` §8, §14) expires
  objects under `chat/` after `Attachments__RetentionDays`, 45 days. It has to
  be a rule scoped to that prefix, because it is the *only* thing that makes
  chat's retention a policy and not a loss. A photo under `chat/` would be
  deleted at 45 days, with its database row still saying it exists.
- **The weekly reaper** (`ChatAttachmentReaper.RunReconciliationAsync`) lists
  `chat/`, and deletes every object in the listing that has no
  `ChatAttachment` row. A progress photo has no such row, by design. Under
  `chat/`, the next weekly pass would have deleted all of them. It lists
  `chat/` only, and a test seeds an object under `progress/` and runs the pass
  to pin that.

Nothing in the type system connects a key's first segment to a retention
policy: it is a string, in a different class, written for a different feature,
and a one-word change to it compiles, passes every server test but the ones
named here, and loses data a month later. The keys are built in exactly one
place (`ProgressPhotoService.FullKey`/`ThumbKey`/`UserPrefix`), from the
caller's id and never from anything in the request, so a client cannot choose
another user's prefix or a path.

**An operations check this adds:** the lifecycle rule on the bucket must be
scoped to the `chat/` prefix. `docs/chat-attachments.md` §14 describes it that
way. If it was ever created for the whole bucket, photos are being expired at 45
days right now; nothing in this repository can see the bucket's configuration.

## 4. A presigned PUT cannot enforce a size

R2 has no presigned POST, and a POST policy is the only S3 mechanism that binds
`content-length-range` into a signature (`docs/chat-attachments.md` §9). So the
URL `POST api/ProgressPhoto/upload` returns will accept any number of bytes the
device chooses to send. The device downscales to fit the cap, but a modified
client does not have to.

Chat pays for this with a lazy `HeadObject` on the download path. Here the
check goes where it can be the gate: **the create**. `POST api/ProgressPhoto`
reads both objects' real lengths (`GetObjectLengthAsync`) before it makes a row,
answers `400 photo_not_uploaded` if either is missing, and for either over
`Attachments:MaxImageBytes` deletes both and answers `400 attachment_too_large`. The thumbnail
has a cap of its own, `Attachments:MaxThumbnailBytes` (256 KB; a 480 px JPEG is tens of KB):
the grid and the console's strip load up to 200 of them, so a "thumbnail" as large as a full
image would make every open cost 200 images.
A photo with no row is invisible to the app, so a refused create leaves
nothing to point at. Two things this does not do, and they are the limits:

- **It does not stop the bytes landing.** An oversized object exists between the
  PUT and the create, and if the create never comes it stays (§7).
- **It does not look at the bytes.** The check is a length, not a format. A
  trainee who uploads something that is not an image gets a tile that shows the
  broken-image icon, and so does their trainer. Reading the object to sniff it
  would put a download in front of the create for a case that only hurts the
  person who did it.

The cap is the server's: the list answer carries `maxImageBytes`, and the app
downscales against that number instead of keeping a second copy, which is the
mismatch `docs/chat-attachments.md` §16 describes (a client number and a server
number, each right, jointly wrong). Photos are not encrypted, so there is no
ciphertext tag to subtract.

## 5. A store that is not there

`DisabledChatAttachmentStore` throws from every method but `IsConfigured`, on the
stated assumption that the one caller checks first. `docs/chat-attachments.md`
§16 is the story of that assumption being written down and enforced nowhere: the
attach button was offered on a deployment with no store, and every upload was a
500 that its retry repeated for ever. Photos are a second caller of the same
interface, and the same assumption would be a second place to make the mistake.
So the contract is held at three layers, none a substitute for another:

- `GET api/ProgressPhoto` answers `{enabled: false, photos: []}` **without
  asking the store anything**. Presigning is offline, so a disabled store is
  caught by the flag, not by catching the throw.
- Every other endpoint answers `503 {error: "attachments_disabled"}`, the same
  body chat uses.
- The device reads `enabled` from the list it already needs, and does not draw
  the add action, or the empty state's button, when it is false. It says so in
  words ("Photos can't be stored on this server right now"), because an empty
  grid with no button looks like a user who has no photos. The console's card
  says the same rather than "no photos yet".

The device's own default is fail-closed: until a read has succeeded the add
action is not there, and a read that failed is an error with a retry, not an
empty list. A test fixture that always wires `InMemoryChatAttachmentStore`
(`IsConfigured => true`) cannot show any of this; the disabled path has its own
tests, against the real `DisabledChatAttachmentStore`.

## 6. Who may read a photo

The owner. And the client's trainer, if and only if there is an Active
relationship at the moment of the read: `ListForTrainerAsync` starts with
`IsActiveTrainerOfAsync` and answers 404 otherwise, like every console read. A
stranger, a trainer whose relationship ended, and a trainer asking about
someone who was never a client are all the same 404. A read is not behind
`RequireEntitledLicenceFilter`: a lapsed trainer can still see what is open to
them (CLAUDE.md, trainer licensing).

Three consequences worth stating, because each is a decision, not an accident:

- **A new trainer inherits the whole history.** Access is the relationship now,
  not the relationship when the photo was taken. A client who changes trainer
  hands the new one a year of photos. The alternative (a trainer sees only
  photos from after their relationship began) is a rule with a date column and a
  query behind it, for a privacy model nobody asked for; the privacy policy says
  "your trainer", and the trainee's screen says who can see them. A client who
  does not want that deletes the photos first, which is what the delete is for.
- **A download URL is a bearer token.** The list mints a fresh presigned GET for
  each object, valid for `Attachments:DownloadUrlSeconds` (15 minutes). A trainer
  whose relationship ends in the minutes after a read still holds working URLs
  until they expire. The access check is at the moment of the read, not of the
  fetch. That is the model every presigned design has; the number to turn down
  if it matters is the TTL.
- **The console's endpoint does not live in the console services** (then one,
  `ITrainerConsoleService`, since split into four: see
  `docs/codebase-architecture-review-2026-10.md` §9; the reasoning below still holds). The
  action takes `IProgressPhotoService` with `[FromServices]`. The service's
  constructor is built by hand in thirteen test files (the measurements change
  touched ten of them for one more argument), and a photo read needs nothing the console
  service has. The check is the same first line, tested at the service and at
  the controller.

## 7. Blobs outlive the row that named them

A foreign-key cascade has no idea an S3-compatible bucket exists
(`docs/chat-attachments.md` §8). `ProgressPhoto.UserId` cascades on the user, so
deleting an account removes the rows and leaves every object behind, with
nothing in the database that says they ever existed. For a photo of someone's
body, that is the privacy failure that matters most in this feature, and nothing
reports it: the delete succeeds, the tests of the delete pass, and the bucket
fills quietly.

`AuthService.DeleteAccountAsync` therefore calls
`ProgressPhotoService.DeleteAllAsync` **before** `DeleteUserAsync`. It lists the
store by prefix (`progress/{userId:N}/`) instead of from rows, which is what also
catches the objects that never got a row (below), and deletes what it finds.
Before, not after: the user id is all it needs either way, but an order where
the account goes first and the blobs second leaves a process that dies between
the two with blobs nobody can name, and the order chosen leaves it with an
account that can be deleted again.

It **never throws, and never blocks the deletion**. A bucket outage, a store that
is not configured or a transient failure is logged with the prefix and the
account is deleted anyway, because blocking would let a failing third party keep
someone's account alive against their wish. The honest limit is that the objects
then stay in the bucket with no account and no row, until someone deletes the
prefix by hand; the log line names it. The code carries a `shortcut:` comment
saying so. If that line is ever seen in production, the upgrade is a prefix
sweep or a retry queue, neither of which is built today.

**There is no orphan sweep**, for the same shape of reason. Upload and create are
two calls, and a device that uploads and then never creates (the app is killed, a
failed upload is removed from the grid, an oversized object is refused) leaves
one or two objects with no row. They stay until the user deletes the account.
Chat has a reaper for this because its objects have rows; progress photos do not
have a row to be uncommitted, and a sweep that lists `progress/` would need an
age, which `IChatAttachmentStore.ListKeysAsync` does not return. It is bounded
(the presigned URL lives ten minutes and the objects belong to the one user who
made them), it costs storage and no one else's privacy, and it is a `shortcut:`
in the service. The verification run below shows one: an object uploaded for a
test of "create with only the full image" is still in the store at the end.

**Superseded since** (`docs/security-upload-paths.md`): the store's listing now
reports each object's length and age, and the weekly reconciliation lists
`progress/` too. It deletes an object with no row once it is a day old (which
covers both the uploads whose create never came and what a failed
account-deletion cleanup left), and a recorded photo whose object was written
after its create. A recorded photo also gets no new upload URL (`409
photo_already_recorded`), and the app goes straight to the create.

## 8. Creating a photo twice

The app mints the photo's id before the first attempt and sends it with the
upload request and the create. That is `docs/sync-architecture.md` part two's
rule applied to something that is not synced: the app cannot tell "the create
failed" from "the create succeeded and the answer was lost", and a server-minted
id would make the retry a second photo. The create goes through
`ClientIds.CreateOrResolveAsync`:

| The id… | The create… |
| --- | --- |
| is new | inserts under it, after both objects are checked |
| names the caller's row | answers with that row |
| names someone else's row | `ClientIdConflictException`, 409 |
| was not sent | mints one |

One of the cases in `ClientIds` is deliberately switched off: *an id the caller
deleted* (410 Gone) is not recorded, because a photo is not a tombstoned root.
It does not need to be. A delete removes both objects, and a stale retry of the
create for that id fails the object check (400) before it can make a row, so
deleting is not undone by a late retry. The upload endpoint refuses (409) an id
that is someone else's row, too, so a guessed id cannot be used to write into
anyone's prefix; the key is under the caller's own id regardless.

The same id is what makes the **retry tile** work. A failed upload stays on the
grid with the picked image, a "retry" and a "remove". Retry sends both PUTs again
(they overwrite) and the create (which answers with the row if it already
landed). Nothing in the tile's state is stored: it is in memory on the screen.

## 9. A moment, not a day

`takenAt` is an instant. The app sends `DateTime.now().toUtc()` at the moment the
photo is added; the server reads a value with no zone as UTC and converts one
with an offset (`ProgressPhotoService.AsUtc`), refuses anything before 2000 or
more than a day ahead (`invalid_taken_at`: a clock set to the wrong year should
not file a photo in 1970 or in the next decade), and writes `timestamptz`. The
app parses it with `ChatTimestamps.parseInstant` (a zoneless string is UTC, a
pre-epoch value is missing data) and only the widget drawing it calls
`toLocal()`, through `DisplayFormat`. `docs/chat-timestamps.md` is the rule; a
photo is the fourth place that follows it.

It is not a calendar day, unlike a measurement (`docs/trainer-console-session-dates.md`)
or a session, which are "the client's local day". A photo is taken at a moment,
and showing it in the viewer's own time zone is right for a photo and wrong for a
day. This also means a trainer in another time zone sees the date their own
clock gives that moment, which can differ from the client's by one.

**The date is the day the photo was added, not the date in the image file.**
Reading it from the gallery file's metadata is unreliable on the platforms that
copy the file before the app sees it (the copy's date is the copy's). There is
no date picker either. A client who adds an old photo from the gallery today
gets today's date; it is a stated limit.

## 10. The device

**One downscaler, one new parameter.** `ImageDownscale.forChat` had a fixed width
of 1600 px. The thumbnail needs 480, and a copy of the method would be a second
place to get the never-upscale rule wrong, so `forChat` takes an optional `width`
that defaults to what it was, and a test pins the default. The thumbnail is made
from the already-downscaled full image, not from the original: decoding a 12 MP
JPEG twice for a 480 px square is a cost for nothing. The name is now slightly
wrong ("for chat"); renaming it would touch the composer for no behaviour.

**Thumbnails are made at upload, not on read.** The alternative is one stored
image and a resize when the grid asks for it. That needs either server-side image
processing (a new dependency in an API that has none, and CPU on the request path
of every grid view) or the whole 1600 px image downloaded to draw a 100 px tile,
which for a 60-photo grid is tens of megabytes of mobile data a time
(`docs/mobile-data-usage.md`). Two small PUTs at upload cost nothing the user
notices and make every later read cheap.

**Two HTTP clients, for two different hosts.** The API calls go through
`ApiClient`, which takes `sharedHttpAdapter` like every other Dio that talks to
the API (`docs/mobile-data-usage.md` §10). The PUT to the bucket reuses
`ChatAttachmentTransfer`, whose bare Dio has no bearer header (R2 refuses a
request carrying both that and a SigV4 query signature), no 401-refresh
interceptor and the long timeouts a slow upload needs. It does not take the shared
adapter, because that pool is the API's connections and this is another host. The
`Content-Length` it omits on the web is the bug in `docs/chat-attachments.md` §15;
reusing the class is how this feature avoided finding it a second time.

**Showing the bytes is `Image.network`.** Unlike chat there is no ciphertext to
decrypt, so the ordinary approach works, with two consequences. A presigned URL is
different on every read (it carries a signature and an expiry), so Flutter's image
cache, keyed by URL, does not hit across reads: a photo is fetched again each time
the screen opens. And **on the web the bucket's CORS policy must allow `GET` from
the console's origin**, because CanvasKit fetches image bytes rather than letting
the browser draw an `<img>`. `docs/chat-attachments.md` §14 lists the same rule for
chat; if it is missing, every thumbnail is the broken-image icon with no message.
A widget test cannot catch it (the test binding refuses every image request, so
the tests assert the error path, and say so), and neither can the local browser
run, whose store is the API itself.

**The states.** The trainee's screen has four, in the order they can occur and
with the error before the empty check: a skeleton in the grid's own shape, an error
with a retry, an empty state (with who can see the photos, and the add button), and
the grid. Over the grid sit the uploads in flight: a tile with a spinner, or one
that says "Upload failed" in words with a retry and a remove, each a 44 px target.
Every tile is one button with a name for a screen reader (the date, and "open").
The viewer pages with swipe and with arrows, because a mouse has no swipe, and
shows "Photo 3 of 12" for the same reason a screen reader has no position. Delete
is a confirmation naming the date and saying the trainer loses the photo too; a
failed delete says so and keeps the photo, and a 404 from a retry is a success.

**The console's card** has four states with words as well as icons: loading (the
screen's own skeleton), an error with its own retry (it has its own failure flag,
so one failing endpoint costs its card and not the client's picture), empty, and
"not available" for a server with no store. Populated is the latest six as
thumbnails and the count of all; a tap opens the viewer over all of them, with no
delete. "Latest six" is deliberate: a horizontal strip would be the obvious shape
and does not scroll with a mouse on the web.

**What a read costs.** The list is the console's read path, so it follows
`docs/trainer-console-loading.md`: bounded (the newest 200, `MaxListed`), one
indexed query (`{UserId, TakenAt}`), and the URLs are minted in memory, since
presigning is offline. It is not one row per client; it is one client's photos,
and Client Detail already loads one client's whole picture. What grows with the
number of photos is the answer's size: two presigned URLs per photo, each a few
hundred characters (the seeded local-store ones are about 200; an R2 SigV4 URL is
longer, an estimate rather than a measurement here), so a client with the full 200
is a few hundred kilobytes uncompressed, read again on every console focus. That
is the cost of minting URLs inline rather than one request per tile, and the
number to cut, if it matters, is the 200.

**Freshness.** Photos are not a live-update area (`DataAreas`): a new area is a
row in a table that exists for synced roots, and nothing here is one. The console
learns of a new photo the way it learns of anything that sends no event, by its
refetch on focus and on reconnect (`docs/sync-architecture.md` part four). A missed
photo costs freshness, never correctness.

**And only on those.** Client Detail reads its photos on the first load, on focus, on a
reconnect and on a retry, **not** when a `ClientDataChanged` names one of the client's
data areas. Every read mints new signed URLs and `Image.network` caches by URL, so a
read re-downloads the whole strip of thumbnails; a client logging meals all day would
cost the trainer that on every burst (the review caught it before it shipped).
`ClientDetailProvider.load(includePhotos: false)` is the area-driven read, and the screen
passes `true` only for a refresh that stands for every client (`ClientRefresh.clientId`
null). Caching by photo id instead would keep the reads but is a second cache for a
problem one skipped read solves.

## 11. The platforms

**iOS crashes without a usage string.** `image_picker` opens the camera and the
photo library; iOS terminates an app that touches either without
`NSCameraUsageDescription` / `NSPhotoLibraryUsageDescription` in `Info.plist`.
Neither key was there. The chat's attach menu has offered both for months, so on
an iPhone "Take photo" has been a crash, not an error: no exception reaches Dart,
no compiler or test sees a property list, and the Android build, where the
developer looks, is fine. The two strings are added, honest about use ("ForgeForm
uses the camera so you can take progress photos and photos to send in chat").

**The microphone was the same bug.** `record` (voice notes) needs
`NSMicrophoneUsageDescription`, and a voice note on an iPhone crashed the same
way. It was not a progress-photo change, so it was added afterwards as the same
one-key fix ("ForgeForm uses the microphone so you can record voice notes in
chat."). Like the other two, it cannot be checked without an iPhone.

**Android needs nothing.** `image_picker` uses the system photo picker and the
camera intent, which need no runtime permission of the app's own. The manifest
already carries the `required="false"` overrides for the camera and microphone
features (`docs/chat-attachments.md` §14), so the device catalog does not shrink.
The camera is offered on phones only (`defaultTargetPlatform` and `!kIsWeb`);
elsewhere the add action goes straight to the file chooser.

## 12. What was rejected

| Rejected | What it would have cost |
| --- | --- |
| A synced root (§2) | A second machinery for the blobs, and the eleven-place checklist, to serve an offline use that does not exist. |
| End-to-end encryption | The chat design's whole apparatus: a per-file key in the message, no server-side thumbnail, no way for a trainer's browser to show one without a key exchange, and a lost key losing the photos. The brief chose private storage and access control, which is what lets a photo survive a reinstall, a new trainer and the web. The cost is that the operator of the bucket can read them. |
| Premium for photos | A gate on the add action and the console's read, a paywall line and an entitlement check, for a feature chosen to be free. A gate on the *write* would have been the measurements mistake in a different place; there is no sync here to wedge, but a free feature needs none of it. |
| Thumbnails resized on read (§10) | Server image processing, or a 1600 px download per tile. |
| Renaming `IChatAttachmentStore` | A dozen files to say a truer name for something that works. It is documented as shared where it is declared and here. |
| A notes field, angle labels | Features nobody asked for, each a column and a form field and a string in two languages. |
| A before/after compare view | A screen. The viewer pages through the photos, which is what a trainer does with them today. |
| A date picker, or the file's date (§9) | See §9. |
| A retry queue that survives leaving the screen | A local table, which is the synced-root machinery back by another name. |
| An orphan sweep, and a retry for a failed account-deletion cleanup (§7) | A listing with ages the store does not return, for objects that cost storage and nothing else. |

## 13. What is deliberately not here

Offline photos, an edit of a photo's date, a note or label on a photo, a
side-by-side compare, a count shown on the roster, push to a trainer when a
client adds a photo, a per-photo share link, a trainer adding a photo on a
client's behalf, video, and any inspection of what the image shows.

## 14. How it was checked

- **Server:** 600 tests pass (573 before). The new ones are in
  `ProgressPhotoTests`: the upload URLs are under `progress/{user}/` and never
  `chat/`; a create needs both objects (three cases); a repeat is one row; an
  object over the cap is deleted and refused, and one at the cap is accepted; an
  absurd `takenAt` is refused, a value with no zone is UTC and one with an offset
  is converted; another user's id is refused at the upload (409) and at the create
  (`ClientIdConflictException`); the list is the caller's own, newest first, with
  URLs under the prefix; a delete removes both objects and the row, someone
  else's id is 404 and leaves its objects, and a store that fails the delete
  leaves the row; an Active trainer sees the photos, a stranger and an ended
  relationship see nothing and a new trainer sees the history; the controller maps
  each outcome to its status (and 401 for a caller it cannot read); a disabled store
  answers `enabled: false` and touches nothing; account deletion removes every
  object under the prefix, including one with no row, and none of anyone else's; a
  store that is down does not block it; a wrong password deletes nothing. The reaper
  has a test that its reconciliation leaves `progress/` alone. `dotnet ef
  migrations has-pending-model-changes` reports none.
- **Device and console:** the model (order, a zoneless time, a malformed entry, a
  sentinel), the provider (loading, error then retry, a refresh that fails, a
  disabled store, an upload that is held, one that fails and is retried under the
  same id, a photo too large to fit, a screen closed mid-upload, delete with a
  confirmed answer, a refused one and a 404), the trainee screen in every state
  including German at 360 dp and the viewer's confirmation and paging, the
  console card in every state, and `ImageDownscale`'s default behaviour and the new
  width: 41 new tests. The Flutter suite passes 1,204 and has the 48 failures it
  had before (39 in `chat_key_store`, `chat_crypto` and `attachment_crypto`, 9 in
  `chat_bubble`).
  Text in these tests is laid out in the test font, so **whether a German date
  fits a 93 px tile is not tested there**; it is the browser sweep's job (§15).
- **Real Postgres 16, with the local object store:** the migration applies on
  boot. Over HTTP, as the seeded users: the seeded list, its URLs and Z-suffixed
  times, a download that returns the bytes that were put, a create under the app's
  id and its repeat (one row), a create with nothing uploaded and with only the
  full image (400), a 9 MB object (400, both gone from the disk), `takenAt` in 1999
  and three days ahead (400), an empty id (400), another user's id at the upload
  (409) and at the delete (404, objects intact), the console as the Active trainer
  (200), as a stranger and for a non-client (404) and with no token (401), a delete
  (204, both files gone, a second delete 404, a late create for the deleted id 400,
  the old download URL 404), and an account deleted with two photos and one object
  with no row (204, the prefix empty on disk, another user's objects untouched,
  no row without a user). The seed is idempotent. The R2 store itself was **not**
  exercised: presigning against R2 and `ListObjectsV2` are the code chat already
  runs, and nothing here ran against a real bucket.
- **A browser:** see §15 for what the browser runs found.

## 15. What the browser runs found

The browser runs use a web bundle built with `FORGE_API_URL` pointing at a local
API on a real Postgres 16, `Attachments__Provider=local` (so the bytes round-trip
through the API itself, `docs/e2e-playwright.md`), and `tools/seed-review-data.mjs`,
which now uploads three photos for the seeded trainee.

- **`progress-photos.spec.ts`** (390 and 1440 px) signs in as the trainee, opens
  the screen, and finds the three seeded photos; adds one through a real file
  chooser, a real downscale in the browser and two real PUTs, and sees four; opens
  the newest, deletes it behind its confirmation, and sees three again, leaving
  the seed as it found it. This is the run that shows what no unit test can: the
  PUT carries no `Content-Length` (`docs/chat-attachments.md` §15), the objects
  come back through the presigned URLs the list hands out, and CORS lets the
  console's origin read them.
- **`client-detail-photos.spec.ts`** signs in as the trainer, finds the card with
  "3 photos" and three tiles, opens the viewer, pages with its arrow, and finds
  no delete.
- **A look by eye** (screenshots at 390, 1440 and, in German, 360 px) with real
  pictures in place of the seed's one-pixel one. The flat grey tiles of the seed
  make "the image loaded" and "the image failed" look alike, which is why the look
  uses real ones.
- **The wrap sweep** (`text-wrap.spec.ts`, new root `progress-photos`, plus the
  existing Client Detail root, English and German, 360 and 1440 px). It found one
  thing: the date on a thumbnail in the console's card, at 360 px in German, was cut
  ("12. Sept. 202…"): the tile is 93 px wide, the label 79 px, and the label's
  padding was 8 px a side. The padding is 4 now, which fits with 6 px to spare. The
  unit test of the same screen could not see it, because text in `flutter test` is
  laid out in a stand-in font whose letters are all a full em wide. The rest of its
  findings on Client Detail at 360 px are the stat-tile captions and paragraphs that
  `docs/text-wrap-check.md` §4 already leaves to wrap. The crawler's "add photo"
  control is on its list of things it never taps (it writes), and a tile it taps
  opens a screen whose controls it has seen before, so the viewer itself is checked
  by the browser specs and by eye, not by the sweep.
- **A server with no store** (the same API, restarted with
  `Attachments__Provider=disabled`): over HTTP, `GET api/ProgressPhoto` and the
  console's read answer `enabled: false` with no photos, and the upload and the
  create answer 503; in the browser the screen says "Photos can't be stored on this
  server right now" and has no add action.

Not checked: a real iPhone (the usage strings are read by iOS, not by any of the
above), a real Android camera, and a real R2 bucket with its CORS policy.

## 16. The general lesson

A blob is a row's shadow, and the shadow has no foreign key. Everything that
protects a row (a cascade, a check constraint, a type) stops at the edge of the
database, and the bucket beyond it is governed by strings: a key prefix that
decides which retention rule and which sweeper own an object, a listing that is the
only way to find what a deleted account left, a presigned URL that cannot say how
big the thing will be. Every one of those compiles, and the tests that were already
there pass over them. So for each blob ask three questions, once, in writing: what
owns it when its row is gone, what deletes it when its owner is gone, and what
checks it when nothing was able to check it on the way in.

And the second one: a capability that is "usually there" needs a flag in the
answer the screen already reads. The disabled store is the case the fixtures never
produce.
