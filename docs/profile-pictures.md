# Profile pictures

> **Note (2026-11-16):** `profile-pictures.spec.ts` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

A user can set a profile picture. Their trainer sees it wherever the Trainer
Console shows that client, and chat shows it on both sides: the trainer sees the
client's, the client sees the trainer's. It is free for everyone.

Until now every person in ForgeForm was two letters in a coloured circle. That
is fine for five clients and poor for forty: a trainer scanning a roster reads
faces faster than initials, and "RM" is two different people in a gym of any
size.

The screens are the small part of this change. One widget already drew every
person, so the picture had exactly one place to appear. What needed thought was
how the picture gets *to* that widget without touching ten API answers, how a
device avoids downloading the same forty faces on every start, and what deletes
a blob when nothing in the database points at it any more. Those are the parts
no compiler checks, and one of them was caught only by a browser.

Line references, where there are any, point at the commit that introduces this
document. It builds on `docs/trainer-progress-photos.md`, which is the first
feature to keep unencrypted blobs in the attachment store; read that first if
the store is new to you.

---

## 1. What was needed

| Need | Where it lives |
| --- | --- |
| Which picture a user has | `User.AvatarId` (migration `AddUserAvatar`), null for none |
| The bytes | one object in the attachment store, `avatar/{userId:N}/{avatarId:N}`, a JPEG at most 256 px wide |
| Set, replace, remove | `api/Avatar`: `POST upload` (a presigned PUT URL), `PUT` (make it current), `DELETE` |
| Who may see whose | `GET api/Avatar`: the caller, plus the other side of each Active relationship |
| The device's side | `AvatarProvider` and `AvatarRepository` in `lib/core/avatars/` |
| Drawing it | `ClientAvatar` (`lib/core/widgets/client_avatar.dart`), unchanged at all but one call site |
| Changing it | `ProfilePictureEditor` on the account screen |

It reuses what progress photos already brought: `IChatAttachmentStore` and its
configuration, `ChatAttachmentTransfer` for the PUT, `ImageDownscale` for the
pixels, the `image_picker` flow and the iOS usage strings.

## 2. One list, not a field on ten answers

The obvious design adds `avatarUrl` next to every `clientName` the API returns.
There are at least seven such places: the roster, Client Detail, the
conversation list, the check-in inbox, the assign sheet's clients, the
trainee's "your coach" status, the auth answer. Each has a DTO, a service that
fills it, a Dart model that parses it and a test fixture that builds it. That is
some thirty edits to say the same thing, and the eighth screen someone adds
later shows initials until somebody remembers.

The question those seven answers would each be answering is one question: *whose
pictures may I see?* For any user the answer is small and has a fixed shape:
themselves, their trainer if they have one, and their clients if they are a
trainer. So there is one endpoint that answers it:

```
GET api/Avatar
{ "enabled": true, "maxBytes": 262144, "me": "<caller's id>",
  "people": [ { "userId": "…", "avatarId": "…", "url": "https://…signed…" } ] }
```

and one provider on the device that holds the answer as a map from user id to
picture. The other half of the trick was already in place and is the reason the
design is this cheap: **every avatar in both clients is drawn by one widget,
`ClientAvatar`, and it already took the person's user id** (as `clientId`, to
pick a stable colour for the initials). So the widget looks its own id up in the
provider:

```dart
final picture = context.watch<AvatarProvider?>()?.bytesOf(clientId, self: self);
if (picture == null) return initialsCircle;
```

Fourteen call sites (roster cards and table, the client switcher, Client Detail,
check-ins, the builder, the assign sheet, console Messages and its context
panel, the conversation row, the trainee's coach chat) got pictures without a
line changing in any of them. The one exception is the trainee's greeting card,
which had no id to pass and keyed the colour on the name; it passes `self: true`,
and the provider resolves that to `me` from the list. The server sends `me`
because widgets on the device have no user id of their own to hand.

This is the payoff of a rule `CLAUDE.md` states for a different reason ("one
shared widget per repeated pattern"). It was written for visual consistency. It
turns out to also be what makes a cross-cutting feature a one-file change.

**The list is the access rule.** The API mints a download URL for exactly the
people in the answer, so there is no second endpoint that takes a user id and
has to decide whether the caller may see it. A stranger, a Pending invite and a
Revoked relationship are simply not in the query:

```csharp
var others = _db.TrainerClients
    .Where(t => t.Status == TrainerClientStatus.Active && (t.TrainerId == userId || t.ClientId == userId))
    .Select(t => t.TrainerId == userId ? t.ClientId : t.TrainerId);
var people = await _db.Users.AsNoTracking()
    .Where(u => u.AvatarId != null && (u.Id == userId || others.Contains(u.Id)))
    …
```

It is one query whatever the roster's length (`TheListIsOneQueryHoweverLongTheRoster`),
which is the rule of `docs/trainer-console-loading.md` for anything a console
reads.

What it costs: the roster and its pictures arrive in two answers, so for a
moment after the console opens a client is initials and then a face. Nothing
jumps, because the picture is the same size as the circle it replaces.

## 3. The field that was already there, and why it is not used

`User.ProfileImageUrl` has existed since April. `PUT api/auth/profile` accepts
any `https` address into it. No client has ever read it.

It looks like the feature, half built. It is the opposite: a column that holds
**an address a user chose**. Rendering it would make a trainer's browser fetch
whatever host a client typed, which hands that host the trainer's IP address and
a timestamp each time the roster is opened, and on the web would also need the
Content-Security-Policy opened to every host (`docs/legal-compliance-eu-de.md`
§17 is why it is closed). `docs/built-in-exercise-images.md` met the same shape
with `Exercise.ImageUrl` and settled it the same way: a stored value is a key
into our own bucket, never an address.

So `AvatarId` is a `Guid`, and the address is built by the server from it:

```csharp
public static string Key(Guid userId, Guid avatarId) => $"{UserPrefix(userId)}{avatarId:N}";
```

from the caller's id out of their token, never from anything in a request. A
client cannot name another user's prefix, a path, or a host. `ProfileImageUrl`
is left exactly as it was, unread. Removing it would be a migration and a change
to a request DTO that shipped apps send, for no behaviour.

## 4. A key that never changes what it holds

The first design question for any picture shown in lists is where it is cached,
and the store makes the usual answer unavailable. The bucket is private, so
every read goes through a presigned URL, and **a presigned URL is different
every time it is minted** (it carries a signature and an expiry). Flutter's
image cache and the browser's HTTP cache both key on the URL, so neither ever
hits. `docs/trainer-progress-photos.md` §10 accepts that for a strip of six
thumbnails on one screen. For avatars it would mean a trainer's phone
downloading the whole roster again on every start, which is the kind of quiet
cost `docs/mobile-data-usage.md` exists to prevent.

The answer is in the key. A new picture is a **new id**; an id never changes
what it names. So the device caches bytes by `avatarId`, not by URL:

```
memory:  Map<avatarId, Uint8List>
disk:    <app support>/avatars/<avatarId>.jpg      (not in a browser)
```

and the URL is only ever used once per picture per device. A reload of the list
(the console does one whenever its roster refreshes) costs one small query and
downloads nothing unless somebody has a picture this device has not seen. The
test `a reload does not download a picture already held` pins that, and the one
after it pins the other half: a failed download is not retried on every frame,
only after the next list.

The disk copy follows `CatalogueImages`: written only if the bytes end in the
JPEG end marker, and checked for it again on read, so a write the app was killed
in the middle of is fetched again and not drawn half-finished.

Two limits, both marked `shortcut:` in the code:

- **No copy in a browser.** The console downloads its roster's pictures once per
  page load. They are about 10–20 KB each. Keeping them would mean IndexedDB.
- **A URL lives 15 minutes.** A picture first drawn later than that after the
  last list (a row far down a long roster, scrolled to after a coffee) fails to
  fetch and stays initials until the next list, which the console's
  focus-and-reconnect refresh brings.

Old files are not evicted individually: a client who changes picture leaves the
old file on the trainer's phone until sign-out wipes the directory.

## 5. Blobs outlive what named them

`docs/trainer-progress-photos.md` §7 is the long version: a database cascade
knows nothing about a bucket. For avatars there are three moments an object
loses its owner, and each needed a decision.

**A picture is replaced.** `SetAsync` writes the column, then lists the user's
prefix and deletes everything except the new key:

```csharp
await _db.Users.Where(u => u.Id == userId)
    .ExecuteUpdateAsync(u => u.SetProperty(x => x.AvatarId, avatarId));
await DeleteAllAsync(_store, userId, _logger, keep: key);
```

Column first, cleanup second, so a failure in between leaves a stale object and
never a user pointing at a missing one. Listing the prefix instead of deleting
"the old id" is deliberate: it also removes an upload that was never made
current (the app was killed between the PUT and the `PUT api/Avatar`), which is
the orphan progress photos have no sweep for. Here the sweep is free because
there is only ever one object worth keeping. A store that fails the cleanup is
logged and the set still succeeds (`AStoreThatFailsTheCleanUpStillSetsThePicture`).

`ExecuteUpdate` is safe here for the reason `docs/sync-architecture.md` warns
about it elsewhere: `User` is not a synced root, so there is nothing for the
change interceptor to miss.

**A picture is removed.** The column is cleared first, then the prefix deleted,
for the same ordering reason.

**An account is deleted.** `AuthService.DeleteAccountAsync` calls
`AvatarService.DeleteAllAsync` before the user is deleted, next to the progress
photos' call. It is a static method taking the store and a logger, so
`AuthService` needed no new constructor argument (its constructor is built by
hand in several test files). It never throws: a bucket outage must not keep an
account alive against its owner's wish. The honest limit is the same as for
photos: if the store is down at that moment, the object stays with no account to
find it by, and the log line names the prefix.

**Sign-out** is the device's version of the same question. The next person to
sign in on this phone must not find the previous account's trainer and clients
in a folder, so `confirmAndSignOut` calls `AvatarProvider.clear()`, which empties
the maps and deletes the directory.

## 6. A size nobody can enforce on the way in

A presigned PUT accepts any number of bytes
(`docs/trainer-progress-photos.md` §4). The app downscales to 256 px before it
uploads; a modified client need not. So the cap is checked where it can be a
gate: `PUT api/Avatar` reads the object's real length before the column points
at it, answers `400 avatar_not_uploaded` if there is no object and deletes an
oversized one with `400 attachment_too_large`.

The cap is `Attachments:MaxThumbnailBytes` (256 KB), not the 8 MB image cap,
and the reason is the roster: a console loads one avatar per client, so an
"avatar" as large as a photo would make every console start cost forty photos.
The list answer carries `maxBytes`, and the app downscales against that number
and keeps no second copy of it.

256 px is enough because the largest avatar drawn is 80 px, on the account
screen, and that is 240 physical pixels on a 3× phone. The picture is not
cropped on upload; a portrait is stored 256 px wide and the widget centre-crops
it to a circle with `BoxFit.cover`. A cropping screen would be a feature of its
own.

## 7. A capability that is not always there

`DisabledChatAttachmentStore` throws from everything but `IsConfigured`. The
contract is the one progress photos set (`docs/trainer-progress-photos.md` §5):
the list answers `enabled: false` without touching the store, every other
endpoint answers `503 attachments_disabled`, and the device does not draw the
edit action unless a list has said `enabled: true`. That default is fail-closed.
Before any read has succeeded there is no button, because a button that leads
to a 503 is worse than no button.

## 8. The bug only a browser found

The first version loaded the list in one place: `PostAuthHome.initState`, the
widget every signed-in user passes through. The unit tests passed. The widget
tests passed. The browser test opened `/settings`, went to the account screen,
and there was no edit button.

`PostAuthHome` is on the route `/`. The browser test navigated to `/settings`
directly, which reloads the app, restores the session from storage and builds
the settings screen **without ever building `PostAuthHome`**. The provider was
never asked to load, `enabled` stayed false, and the screen correctly hid an
action it had been told nothing about. On a phone this is the path a deep link
or a restored route takes; on the web it is every reload.

No unit test could see it, because a unit test constructs the provider and
calls `load()` itself. The bug was not in any function. It was in the
assumption that one screen is on every path, and the only thing that tests a
path is something that walks it.

The fix moves the trigger to the one place that *is* on every path, the avatar
itself:

```dart
Uint8List? bytesOf(String userId, {bool self = false}) {
  if (!_asking) load();
  …
```

The first avatar drawn, on whatever screen, reads the list, once. The explicit
loads stay for what the lazy one cannot know: `PostAuthHome` on a fresh sign-in
(a different account from the last), the console when its roster refreshes (a
new client, a changed picture), and the coach chat when it opens (the trainer
may have set one since). `clear()` resets the flag.

`CLAUDE.md` records the same shape twice already (`ProfileSetupGate` waiting on
the wrong flag, `HealthConsentGate` reading the login response a restored
session skips). The rule they share: **state a screen needs is loaded by
something on every route to that screen, not by a screen that is usually
before it.**

## 9. The states

`ClientAvatar` has, on purpose, no loading and no error state. A picture that
is not here yet, a user with none, a download that failed, a decode that failed
and a screen with no provider above it all draw the same thing: the initials
that were there before this change. A spinner in forty roster rows would be
worse than the thing it reports, and a failed picture is not an error the
trainer can act on.

The editor is where states matter:

- **No store, or not asked yet:** the avatar, no button, no visibility line.
- **Ready:** a 44 px camera button on the avatar with the tooltip "Change
  profile picture", on `ForgeColors.forgeOrangeFill` under a white icon (the
  raw orange fails contrast in the dark theme), and a line saying who sees the
  picture.
- **Saving:** a scrim and a spinner over the avatar, the button disabled.
  `setMine` also sets its `busy` flag before its first `await`, so a double tap
  is one upload even if a frame has not disabled the button yet
  (`docs/food-details-ui.md`).
- **Failed:** a snackbar that says what failed and what to do; the old picture
  stays.

The sheet offers "Take a photo" only on a phone, "Choose from gallery"
everywhere, and "Remove picture" only when there is one, behind a confirmation.

## 10. What is deliberately not here

| Left out | Why |
| --- | --- |
| A picture beside every chat bubble | A thread has two people; the header already shows who the other one is. |
| A cropping screen | Centre-crop is right for most portraits; a crop tool is a screen and a dependency. |
| A live event when someone changes their picture | The console's roster refresh already reloads the list; a missed change costs freshness. |
| The sender's picture in a push notification | The push is data-only and the device writes the notification (`docs/chat-encryption.md`); it would need the bytes on disk before the push arrives. |
| A synced root | The same reasoning as `docs/trainer-progress-photos.md` §2: a blob cannot ride the sync channel, and there is nothing to do with a picture offline. |
| End-to-end encryption | A trainer's browser has to show the picture; the bucket's operator can read it, as with progress photos. The privacy policy says who sees it. |
| A premium gate | Chosen to be free. |

## 11. How it was checked

- **Server:** 851 tests pass. `AvatarTests` (11 new): the upload URL is under
  `avatar/{user}/` and neither other prefix; a set with no object is refused and
  the old picture stays; an object over the cap is deleted and refused; a new
  picture replaces the old and deletes its object and a stray upload, leaving
  another user's alone; a store that fails the cleanup still sets the picture; a
  remove clears the column and the objects; the list is the caller and the other
  side of each Active relationship, in both directions, and not a stranger, a
  Pending or a Revoked one, nor a client with no picture; the list is one query
  for a roster of thirty; a disabled store answers `enabled: false` and each
  outcome; the controller's statuses; account deletion removes the user's
  objects and nobody else's. The reaper test now also seeds an `avatar/` object
  and shows the weekly pass leaves it.
- **Device:** `test/avatars/avatars_test.dart` (19): fetch once then held, the
  lazy first read, no re-download on reload, a failed download retried only
  after a list, a failed list keeping what is shown, set without a download, the
  double-tap guard, a failed and an oversized upload keeping the old picture,
  remove needing confirmation from the server, fail-closed before a read and
  without a store, sign-out; `ClientAvatar` with no provider, with a picture, and
  with one that cannot be fetched; the editor with no action, a labelled 44 px
  action in German at 360 px, a set, a failure message and a confirmed remove.
  The whole Flutter suite passes 1,692; its 39 failures are in
  `chat_key_store`, `chat_crypto` and `attachment_crypto`, as before this change.
- **Real Postgres 16 and the local object store, over HTTP:** the migration
  applies on boot; 401 without a token; an empty list with `me`; a set with
  nothing uploaded (400); an empty id (400); a 300 KB object (400, gone from the
  disk); a first picture, a stray upload and a second picture, after which
  exactly one file is on disk; the client's list contains the trainer's picture
  and the URL returns the bytes that were put.
- **A browser** (`e2e/tests/profile-pictures.spec.ts`, 1440, 800 and 390 px):
  the trainee opens the account screen, sets a picture through a real file
  chooser, a real downscale and a real PUT; a second browser signs in as the
  trainer and the console requests the object; the trainee removes the picture
  behind its confirmation, and the store's directory for them is empty. This is
  the run that found §8. Looked at by eye, with drawn portraits in place of the
  fixture's one-pixel image, on the account screen, the roster, the console's
  Messages (conversation row and context panel) and the trainee's coach chat
  header, where the client sees the trainer's picture.

Not checked: a real iPhone or Android camera, and the production R2 bucket. Two
things about that bucket matter and nothing in this repository can see either:
its CORS policy must allow `GET` from the console's origin (already needed for
progress photos), and its 45-day lifecycle rule must be scoped to `chat/`, or it
deletes every avatar six weeks after it is set.

## 12. The general lesson

Two, and they pull in the same direction.

When a feature has to appear "everywhere a person is shown", count the places
that draw a person before counting the places that fetch one. Here there was one
drawer and ten fetchers, and the feature belonged to the drawer. Had there been
ten hand-rolled circles, the honest first commit would have been making them
one.

And a thing loaded "at startup" is loaded at *a* start. Ask which routes reach
the screen that needs it, and put the load on something all of them build. The
test that proves it is the one that arrives by the unusual route.
