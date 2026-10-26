# Chat media hygiene: what a peer's bytes and numbers can do on your device

Chat attachments are end-to-end encrypted (`docs/chat-encryption.md`,
`docs/chat-attachments.md`). That protects them from the server, but it means
the server can't check them either. Everything in an attachment's manifest
(`ChatAttachmentRef`) and everything in its bytes was chosen by whoever sent
the message. A security audit found four places where the receiving app
trusted those choices more than it should. This document explains each one,
why nothing in the build caught it, and the rule each fix leaves behind.

Line references are to the commit that introduced this document.

All four are the same kind of mistake. A value was checked for being the
right *type*, but nobody asked what *range* a hostile sender could put in it.
`width` is an `int`. `name` is a `String`. The bytes are a `Uint8List`. The
compiler is happy with all of them, and every test used friendly values,
because the people who wrote the tests were also the senders.

---

## 1. A document that runs when you open it (L12)

### What was wrong

Opening a received document writes it to a temp file named by
`safeAttachmentFileName` and hands that file to the OS. On Windows, macOS and
Linux this goes through `url_launcher` (`attachment_opener_io.dart`), and the
desktop shell picks what to do **by extension**. For `.pdf` that means opening
a viewer. For `.exe`, `.bat`, `.cmd`, `.scr`, `.js`, `.vbs`, `.hta`, `.lnk`,
`.msi`, `.ps1` and many more, it means running the file.

The sanitiser in §17 of `docs/chat-attachments.md` was built to stop path
traversal, and it does. It was never asked to stop a disguise, and three
disguises got through:

| Peer sends | Sanitiser returned | Tile showed | OS did |
|---|---|---|---|
| `Lab‮fdp.exe` | unchanged | `Labexe.pdf` (U+202E reverses what follows) | runs an `.exe` |
| `plan.pdf` + 60 spaces + `.bat` | unchanged | `plan.pdf      …` (the ellipsis hides the rest) | runs a `.bat` |
| empty name, mime `application/x-bat` | `chat_doc_a.bat` | the raw empty name | runs a `.bat` |

The third row comes from the fallback name. It takes its extension from the
MIME subtype, and the MIME type is also chosen by the peer.

### Why nothing caught it

`safeAttachmentFileName` had good tests, but they all asked one question: does
the file land in the directory we chose? None asked whether the file is safe to
open. On Android and iOS that second question mostly answers itself, because
neither will run a file you tap. It only matters on a desktop, and the test
host is a desktop. So the tests could have caught it. Nobody wrote the test,
because "open" sounded like a viewer.

### What changed

- **The sanitiser now removes Unicode format characters** (`\p{Cf}`: the bidi
  overrides and isolates, zero-width characters and the BOM). It also turns
  every run of whitespace into a single space. `Lab‮fdp.exe` becomes
  `Labfdp.exe`, and the padded name becomes `plan.pdf .bat`.
- **The tile and its screen-reader label show the sanitised name.** That is
  the name the file is saved and opened under, so what you read is the file
  you get.
- **On a desktop, a file is opened only if its extension is on an
  allowlist** (`isOpenableAttachmentName`): documents, pictures, audio and
  video. Anything else returns the new `AttachmentOpenOutcome.refused` before
  a byte is written, and the bubble says "This file type can't be opened from
  chat on a computer".

We chose an allowlist, not a denylist. Windows has dozens of extensions that
run code, and Microsoft keeps adding new ones (`.appref-ms`,
`.settingcontent-ms`, `.library-ms`, …). A denylist that misses one gives an
attacker a double-click on someone else's machine. An allowlist that misses
one costs a trainer a file they have to open some other way. The second
failure is the one we can afford.

We left these as they were:

- **Phones.** `open_filex` hands Android an intent with the MIME type, and
  installing a package needs a permission this app doesn't request. iOS won't
  run anything you tap.
- **The web.** There the "open" is a browser download. The browser shows the
  real name (now with no bidi override in it) and applies its own download
  protections, and the user still has to run the file themselves.

We did not add a check that the MIME type and the extension agree. Once the
extension is on the allowlist, the OS opens the file by its extension, so
agreement adds nothing.

**The rule:** what a field may contain depends on what reads it.
A name that the OS will open needs more than "lands in the right
directory". It needs "the shell won't run it", and on a desktop only an
allowlist can promise that.

---

## 2. A download with no size limit (L26)

### What was wrong

`ChatAttachmentTransfer.download` read the whole response into memory,
whatever its size. The only size check was on the server, in
`MintDownloadAsync`: it reads the object's length when it signs the URL and
refuses one longer than declared. That check happens once, before the GET.
The uploader's presigned PUT URL is still valid for a while after that, so the
object can be replaced between the check and the download. An object store
that misbehaves could also return anything. On the client, nothing set a
ceiling. The same transfer class downloads trainers' demo videos too.

### Why nothing caught it

Every test fake returned a few bytes. A fake that streams 300 MB is the only
kind of test that shows the problem, and nobody had a reason to write one.
Measured before the fix: a fake adapter streaming 300 MB of zeros had the
whole 300 MB read and returned.

### What changed

`download` now takes a required `maxBytes`. It cancels with a `CancelToken`
inside `onReceiveProgress` if either of these goes over the limit:

- the declared `Content-Length`, which cancels before the body is read
- the running total of bytes received, which cancels at the chunk that goes
  over

The cancel raises a `DioException`, and both callers already treat that as a
failed download. It works the same way on the web, where cancelling aborts
the XHR.

Each caller sets the limit from numbers the peer can't raise alone:

- **Chat** uses `min(ref.size + 16, the server's cap for that kind)`. A valid
  ciphertext is exactly the plaintext plus the 16-byte GCM tag, so even one
  extra byte means the download is wrong. `ref.size` comes from the peer, so
  the server's cap (`ChatAttachmentCapabilities`, now passed into
  `ChatAttachmentProvider` through `capabilities:`) is the ceiling. Before the
  capabilities answer arrives, the cap is the API's default.
- **Demo prefetch** uses the `byteLength` the server confirmed when the
  trainer's upload landed.

`maxBytes` is required, not optional, so that a new caller has to choose a
limit. A default would have been the same unlimited download under another
name.

**The rule:** the server checking an object at one moment does not limit
what arrives at a later moment. Whatever reads bytes off the network sets its
own limit, from a number that it trusts.

---

## 3. A small file that decodes to gigabytes (L27)

### What was wrong

A picture appears as soon as its bubble paints: `Image.memory(bytes)`, with no
other check. An image decoder allocates the image's full decoded size before
it decodes a single row. A PNG header can claim 30000 × 30000 pixels in a few
kilobytes, which is 3.6 GB once decoded to RGBA. The decrypted bytes are also
saved permanently in `AttachmentStore`, so the same bytes would be decoded
again every time the thread opened.

### Why nothing caught it

Every test picture was a real, small image. The sender re-encodes every
picture at most 1600 px wide (`ImageDownscale.targetWidth`), so honest data
never comes near the problem. The limit only ever existed in the sender's
code, and the receiver assumed every sender runs that code.

### What changed

`pictureFitsDecode` (`lib/feature/chat/domain/picture_bounds.dart`) reads the
picture's size from its header with `package:image`, which the app already
depends on, and decodes no pixels. It allows only JPEG, PNG, GIF and WebP,
the formats where the header gives the size the engine will allocate, and only
up to `maxPicturePixels` = 1600 × 16384. Here is how we chose that number: an
honest picture is at most 1600 px wide, and 16384 px is the tallest texture
most GPUs can draw. Anything else is refused, and that includes ICO, BMP,
WBMP, a header that doesn't parse, and any format Flutter can decode but this
check can't read. It fails closed, and an honest sender only ever sends JPEG.

`ChatAttachmentProvider.fetch` runs this check after the shared future
resolves, so it applies wherever the bytes came from: a download, the memory
cache, or this device's store. A picture stored before the fix is checked too.
A refused picture shows the failed tile. The full-screen viewer only ever gets
bytes the tile already has, so this one check covers it as well.

We rejected the lead's first suggestion, `cacheWidth`/`ResizeImage`, as the
limit. A resize target isn't a cap. A format that can't be decoded at a
smaller size (PNG among them) is decoded at full size first and scaled
afterwards, so the allocation happens anyway.

The widget test for this found a second bug. `ChatBubble` calls
`ensureAutoFetched` on every build, and that refetched a picture in *any*
state that wasn't stored or in flight, `downloadFailed` included. So every
failed picture refetched on the rebuild that its own failure triggered, which
is an endless loop (and a "markNeedsBuild during build" assertion in debug).
It already happened for any picture whose download failed, a phone going
offline included. Auto-fetch now runs only from `notDownloaded`. A retry is
the user's tap, as the tile's own label already said.

**The rule:** a limit the sender enforces is not a limit for the receiver.
Measure what you're about to allocate before you allocate it.

---

## 4. An aspect ratio of zero (L28)

### What was wrong

The picture and video tiles keep space for the image before its bytes arrive,
using `AspectRatio(width / height)` from the manifest. The old code only
checked `height > 0`. With `w = 0` or `w = -5`, `AspectRatio`'s assert failed
in debug. In release, the list item got an unbounded or negative height,
which broke the layout of the whole thread. `w = 1, h = 1000000` passed every
check and produced a list item a million times taller than it was wide.

### Why nothing caught it

The widths in the tests were 800 × 600 and 1280 × 720. `int` allows zero and
negative numbers, and no test sent one.

### What changed

`ChatAttachmentRef.aspectRatio` returns null when either dimension is missing
or not positive, and otherwise clamps the ratio to between 0.2 and 5. Both
tiles use it, with their existing defaults (4:3 for pictures, 16:9 for video)
when it is null. A real long screenshot is about 1:5, and `BoxFit.cover`
crops whatever doesn't fit.

We considered treating non-positive sizes as missing in `tryFromJson`. That
would have fixed the parse but not the arithmetic: a positive but absurd ratio
still needs the clamp. A getter on the model puts both rules in one place,
which both tiles read.

**The rule:** a number from a peer that controls layout gets a range, not
just a type check.

---

## Tests left behind

| Lead | Test | Shows |
|---|---|---|
| L12 | `test/chat/attachment_filename_test.dart` › *a disguised executable* | bidi stripped, padding collapsed, allowlist |
| L12 | `test/chat/attachment_opener_io_test.dart` | the real desktop branch refuses before writing |
| L26 | `test/chat/chat_attachment_transfer_download_test.dart` | a 300 MB stream stops at the limit, with or without Content-Length |
| L26 | `test/chat/chat_attachment_provider_test.dart` › *download bound* | chat's limit is `size + 16`, capped by the server's cap |
| L27 | `test/chat/hostile_attachment_test.dart` › *a picture too big to decode* | 8000² and a 30000² header never reach `Image`, an ordinary one still does |
| L28 | `test/chat/hostile_attachment_test.dart` › *a degenerate width or height* | 0, −5, 1×0 and 1×1000000 lay out and scroll, picture and video |

Every row was written first and run against the old code, and each one
failed as the lead predicted. The 30000² header-only case was run only after
the fix, because before it the test would have tried a 3.6 GB allocation in
the test runner.
