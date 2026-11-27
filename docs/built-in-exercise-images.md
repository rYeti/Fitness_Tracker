# Built-in exercise pictures: a key, a bucket of their own, and nothing when in doubt

> **Note (2026-11-16):** `active_workout_layout_test` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

None of the 873 built-in exercises showed a picture. The pictures had been in
the repository all along. This document explains why nothing noticed, what the
change does, and the rules it leaves behind. It also covers what has to happen
outside the code before anyone sees a picture (§6). Until then the feature
stays off, on purpose.

Line references are to the commit that introduced this document.

---

## 1. What was missing, and why nothing said so

The built-in catalogue is the free-exercise-db dataset, kept as
`fittnes_tracker/exercises/exercises.csv`. Every one of its 873 rows has an
`images` column listing two photos, `<id>/0.jpg` (start position) and
`<id>/1.jpg` (end position). `tool/generate_seeds.py` read the name,
instructions, category and muscles from each row and skipped `images`.

Downstream, everything was ready and empty. The API has `Exercise.ImageUrl`.
So do the DTOs and the request body, and the device table has `image_url`
(listed in `sync_triggers.dart`, so a custom exercise even pushes it). All of
it carried `""` or null. No widget in the app read `exercise.imageUrl`.

Nothing could report this. An empty string is a valid value for a
non-nullable text column, and a field nobody reads breaks no test. The
compiler sees a fully wired property. The lesson is the one
`docs/logged-set-sync.md` drew for set fields: **a column on both sides is
half a feature**. The producer that fills it and the consumer that reads it
are the other half, and neither fails when it is missing.

Video is out of scope by decision, not by accident.
`docs/exercise-demo-videos.md` records that ForgeForm will not license a
third-party video library. Video stays the trainer's own demo, and the two
appear side by side (§5).

## 2. Where the pictures live

| Option | Why not |
|---|---|
| Hotlink `raw.githubusercontent.com` (what the dataset's README suggests) | A third party gets every viewer's IP address, which `docs/legal-compliance-eu-de.md` exists to prevent. GitHub also rate-limits raw links. |
| Bundle them in the app | 1,746 pictures are 64.7 MB even after re-encoding to 600 px (§6), added to every install and every release of a 120 MB bundle. |
| Stream through the API | Every picture would cost Cloud Run egress and a possible cold start, for public, unchanging bytes. |
| Presigned URLs, like chat and progress photos | A presigned URL changes on every read, and an image cache keys by URL, so nothing would ever be cached (`docs/trainer-progress-photos.md` hit exactly this). |
| **A public R2 bucket of their own, behind a custom domain** | Chosen. Stable URLs, cached by browsers and by the device, and no new processor: Cloudflare is already named for R2. |

**Of their own** is the load-bearing part. The first plan used a public
`catalogue/` prefix in the existing attachment bucket. An R2 custom domain
makes a *whole bucket* public, though, not a prefix. That bucket holds chat
ciphertext, and also progress photos and demo videos in **plaintext**
(`docs/trainer-progress-photos.md`, `docs/exercise-demo-videos.md` §1). Their
keys are hard to guess, but "hard to guess" would then be all that protected
someone's body photos. A separate bucket keeps the attachment bucket private.

The host is `catalogueMediaUrl` (`lib/core/network/server_config.dart`),
read from `--dart-define=FORGE_MEDIA_URL`, like `FORGE_API_URL`. **Its
default is empty, and empty shows no pictures.** No bucket exists yet, and a
build pointed at a host that doesn't answer would only fail more slowly.

## 3. A key, never an address

An exercise's `imageUrl` holds `catalogue/Barbell_Squat`: no scheme, no host,
no frame. `CatalogueImages.urlsFor`
(`lib/feature/gym_tracking/data/catalogue_images.dart`) appends the host and
`/0.jpg` or `/1.jpg`. It does that **only** for a string matching
`^catalogue/[A-Za-z0-9_-]+$`. Anything else means no pictures.

The filter is a security rule, not tidiness. The API stores whatever string a
client sends in `ImageUrl`. A custom exercise can carry any string, and a
trainer's exercise is *copied* into a client's library with its `ImageUrl`
(`ExerciseService.CopyExerciseAsync`). An app that rendered whatever address
it found there would let a trainer put
`https://tracker.example/pixel.gif?client=…` on an exercise and learn when
each client opened it, from the client's own phone. Accepting only a key of
our own shape means a row can never point a device anywhere else, so the
server's lax validation does no harm. The `..`, `?` and `//` cases are pinned
in `catalogue_images_test.dart`.

A key also keeps the host out of the data. Moving the bucket changes one
build setting, not 873 rows on every device plus the server.

## 4. How the keys reach the rows

There are two copies of the catalogue, filled two different ways.

**The device's** comes from `lib/core/seed_exercises_data.dart`, which the
generator writes. It now emits `imageUrl: 'catalogue/<csv id>'` for every
exercise. (It also imported a model path that moved in the architecture
review; that is fixed, and regenerating otherwise reproduced the committed
file exactly.) Regenerating bumped `kExerciseSeedVersion` to 3. On an
existing install that bump runs `_refreshTranslations`
(`lib/core/seed_exercises.dart`), which now compares and writes `imageUrl`
alongside the German text. Built-in rows have no sync trigger
(`WHEN is_custom = 1`), so this pushes nothing. The name
`_refreshTranslations` is kept because `CLAUDE.md`, the changelog and
`docs/test-phone-findings-2026-10.md` cite it.

**The server's** built-ins are not created from this repository:
`docs/exercise-demo-videos.md` §2 notes they were seeded outside EF. The
`BuiltInExerciseImages` migration sets their keys with one
`UPDATE … FROM (VALUES …)` built from the CSV. Three choices in it are
deliberate:

- **Matched by name, ignoring case.** This is how the device already links
  its seeded built-ins to the server's ids (`_syncSystemExerciseIds`). A name
  is not an identity, but here it is the only key both sides share. A server
  row whose name the CSV lacks keeps `""` and shows no picture, which is the
  safe direction to fail.
- **Frozen.** The 873 pairs are written into the migration, not read from the
  CSV at deploy time. A migration is history, and one that changed with a
  file would mean something different on each environment. A later CSV
  change needs its own migration.
- **`UpdatedAt` stamped in the same statement**, because the `SaveChanges`
  interceptor cannot see raw SQL (`docs/sync-architecture.md`). Built-ins are
  not in the sync feed today, so nothing reads the stamp. The rule is kept
  anyway, so it still holds the day they are.

The migration was applied and rolled back against Postgres 16 with an exact
name, a differently-cased name and an unknown one; only the first two got
keys, and `Down` cleared them.

Devices don't need the server's keys for their own built-ins. Linking stamps
only the server id (`markExerciseSynced`). The server's key matters for a
built-in the device has no seeded copy of (created from the catalogue, which
now carries the key) and for anything that reads exercises from the API.

## 5. On screen

`ExerciseImages` (`lib/feature/gym_tracking/presentation/widgets/exercise_images.dart`)
shows the two frames side by side, at the photos' 3:2 shape with 8 px
corners. It appears in two places, both where an exercise's description is
read:

- the exercise card in the workout builder, when expanded (`create_view.dart`), and
- the exercise sheet that opens from the exercise list (`exercise_form_sheet.dart`).

It is not in the exercise list as thumbnails (many pictures per screen, so
the heaviest on data), not in the active workout (`active_workout_layout_test`
keeps reps and weight above the action panel) and not in the Trainer Console.
Those were decided against, not forgotten.

Its states follow `WatchDemoButton`'s rule of "nothing at all where there is
nothing to show":

| State | What shows |
|---|---|
| Not a picture key, or no host configured | nothing, and no request |
| Loading | two blank 3:2 tiles in `surfaceContainerHighest`, so the layout doesn't jump |
| Loaded | the two photos, labelled "Start position" / "End position" for screen readers (German: "Startposition" / "Endposition") |
| Either fails (offline and never seen, or a broken file) | the whole widget, gap included, collapses to nothing |

A failure gets no error message and no retry button. That is a deliberate
exception to the "every screen has an error state" convention: these are
illustrations beside a description that already says what the exercise is,
and a red banner over a missing photo at the gym would be noise. When a
trainer has attached a demo video, the "Watch demo" button still shows as
before. The two don't replace each other.

## 6. Caching, and turning it on

**On a phone or desktop**, each picture is kept on the device after it is
first seen, in `<app support>/exercise_images/<id>_<frame>.jpg`. It is read
back from there next time. There is no prefetch: a user who never opens an
exercise never downloads its pictures. A file without the JPEG end marker
(`FF D9`) was cut short by the app being killed mid-write; it is fetched
again rather than drawn half-done, and an answer that isn't a whole JPEG is
never kept. The pictures are public and not anyone's data, so they survive
sign-out. They are never evicted: at most the whole catalogue, 64.7 MB, if
someone opens every exercise.

**In a browser**, nothing is written. The bucket's
`Cache-Control: immutable` lets the browser keep each picture.

To turn it on, do these in order:

1. **Settle the licence.** free-exercise-db is Unlicense (public domain). It
   restructured `wrkout/exercises.json`, which also calls itself public
   domain. Neither says where the photographs came from. Check their origin
   before serving 1,746 of them from a commercial app's domain.
2. **Create the bucket.** Make a new R2 bucket in EU jurisdiction, like the
   attachment bucket (`docs/legal-compliance-eu-de.md` §3), and attach a
   custom domain (for example `media.<your domain>`).
3. **Allow the web console's origin.** Add a CORS rule allowing `GET` from
   the web origins (`WEB_ORIGIN` / `WEB_ORIGIN_ALT`). The web build fetches
   the bytes with XHR, which the browser refuses without one.
4. **Build and upload the pictures.** From `fittnes_tracker/`:

   ```bash
   git clone https://github.com/yuhonas/free-exercise-db /tmp/fedb
   ```

   ```bash
   git -C /tmp/fedb checkout f00c92c7dcf1216a928a52c3706c7ce8e2f71ed5
   ```

   ```bash
   python3 tool/build_catalogue_images.py /tmp/fedb/exercises /tmp/catalogue
   ```

   ```bash
   rclone copy /tmp/catalogue r2:<bucket>/catalogue --header-upload "Cache-Control: public, max-age=31536000, immutable" --header-upload "Content-Type: image/jpeg"
   ```

   The build writes 600 px JPEGs (quality 80, metadata stripped) and asserts
   every one is whole. Keys are immutable: a changed picture goes under a new
   key prefix, never over an old one, or devices keep the old one forever.
5. **Point the app at it.** Set `defaultValue` of `catalogueMediaUrl` to the
   custom domain, as `serverUrlDefault` does for the API. Nothing passes
   `--dart-define` in the release workflows today.
6. **Update the privacy policy.** Its Cloudflare R2 row should mention
   exercise pictures. Only an IP address reaches the bucket, and only after
   sign-in, so `app-boot.spec.ts` (which checks requests at boot) is unaffected.

The API migration needs none of this. It only writes keys, which no build
turns into requests until step 5.

## 7. What outlives this change

- **A field nobody fills and nobody reads is invisible.** Wiring a column
  through every layer feels finished, and every type check agrees. The
  question to ask is "what writes it, and what shows it?"
- **Store a key, not an address, for anything a device will fetch.** An
  address in user-writable data is an instruction to make a request, given
  by whoever wrote the row. A key of a fixed shape, resolved against a host
  the build chose, can't be turned into one.
- **"Public" is decided per bucket.** Before you make a prefix public, check
  what the switch actually exposes.
