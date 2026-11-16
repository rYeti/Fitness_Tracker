# Releasing to Google Play

`.github/workflows/android-release.yml` builds the signed app bundle and
uploads it to Google Play. Once the secrets below exist, releasing is:

```bash
# 1. write the notes under `## Unreleased` in CHANGELOG.md  — engineering record
# 2. write the notes under `## Unreleased` in PLAY_NOTES.md — what users read
#    and the same blurb in German under `## Unreleased` in PLAY_NOTES.de.md
git commit -am "Notes for the next release"
git push origin main
# 3. Actions -> Android Release -> Run workflow
```

You do **not** touch the build number. The workflow computes it, publishes,
and then commits the version and the stamped headings back — see
[Why the build number is CI's job](#why-the-build-number-is-cis-job) for what
went wrong when this was manual.

Both note sections are mandatory, and the preflight step checks them before
installing anything, so a forgotten one costs seconds rather than a confusing
rejection from Play.

The one thing still yours to decide is the version *name*: bump `1.0.2` to
`1.0.3` in `pubspec.yaml` when a release deserves it. Leave the `+N` alone.

## The three files a release touches

### `fittnes_tracker/pubspec.yaml` — the version, and the only place it lives

```yaml
version: 1.0.3+12
#        ^^^^^ versionName    ^^ versionCode — written by CI
```

The **name** is yours; the **build number** is a record of what last published,
written by the release workflow after a successful upload. Editing it by hand
does nothing useful: the next release is computed as one above the highest
`play/*` tag anyway, and `flutter build appbundle --build-number` overrides
whatever the file says.

`android/app/build.gradle.kts` does **not** need editing: it sets
`versionCode = flutter.versionCode` and `versionName = flutter.versionName`,
both of which the Flutter Gradle plugin derives from the pubspec line and the
`--build-number` flag. Same for iOS.

The git tag carries the version name only — `1.0.3+12` is tagged `v1.0.3`.

### `CHANGELOG.md` — the engineering record

The full account of what changed, at whatever length it takes. Nothing here is
published anywhere, so there is no limit on it; the preflight step only checks
that a non-empty `## Unreleased` section exists, as a guard against releasing
with no notes written at all.

### `PLAY_NOTES.md` — the blurb users read on the store listing

The workflow extracts the `## Unreleased` section and publishes it verbatim as
the `en-US` release notes, and does the same with `PLAY_NOTES.de.md` for
`de-DE`:

```markdown
## Unreleased

- Fixed the calorie ring not refreshing after editing a meal.
```

Two rules the preflight step enforces, in both files:

- **The section must exist and be non-empty.** On a successful publish the
  workflow renames the heading to the version it went out as, so
  `## 1.0.3+12` is history — it is what those users are reading on the store
  right now. Nothing new belongs in a stamped section, and a release with
  nothing under `## Unreleased` fails instead of reshipping the last blurb.
- **It must fit in 500 characters** — Play's per-locale limit. The check is a
  hard failure rather than a truncation, because truncating cuts a sentence in
  half in front of real users. If a blurb is over, cut it down; the detail it
  loses is already in `CHANGELOG.md`.

Play renders the notes as plain text, so write prose and bullets — Markdown
links, headings and emphasis all show up as literal punctuation.

The languages are listed once, in the workflow's `PLAY_NOTES_FILES`
(`en-US=PLAY_NOTES.md de-DE=PLAY_NOTES.de.md`); each pair becomes one
`whatsnew-<locale>` file and one entry in the release's notes. Adding a
language is a new file and a new pair, nothing else — the stamp step lists the
files too, so add it there as well.

German is the second language because the app itself ships in German, and
until 1.0.2+40 a German phone was shown the English blurb (Play falls back to
the default language when a release has no notes in the reader's).
Making the German file **mandatory** rather than optional is deliberate: an
optional translation is one that silently stops being written, and nothing
would report it — the release would still publish, just in English again. A
German blurb is usually longer than its English source, so expect to cut the
translation, not the original, to fit 500.

Play only accepts notes in a language the app's store listing has. `de-DE`
must therefore stay a translation under **Grow users → Store presence → Main
store listing**; if it is removed, the release step fails at the track update
rather than publishing without it.

## Two rules Play enforces that bite hardest

- **`versionCode` must increase on every upload, forever.** Reusing a number is
  rejected. Numbers are burned even by uploads you later discard — including
  ones you upload as a draft and never roll out. This is the rule the workflow
  now handles for you: it releases one above the highest `play/*` tag, and
  tags the release it just published.
- **The upload key can never change.** If the keystore is lost, no future
  update can be published to the existing listing without Google's key-reset
  process. Keep the `.jks` backed up somewhere other than CI.

## Where releases land

A tag push publishes to the **internal** track — visible to internal testers
within minutes, no review, not public. Promote to production from the Play
Console when you're happy.

To target another track directly, run the workflow manually
(Actions → Android Release → Run workflow) and pick the track and status
(`completed` or `draft`; a staged rollout is started from the Console).
Nothing auto-ships to production.

## Required repository secrets

Settings → Secrets and variables → Actions.

| Secret | What it is | |
| --- | --- | --- |
| `KEYSTORE_BASE64` | The upload keystore, base64-encoded | required |
| `KEYSTORE_PASSWORD` | Its store password | required |
| `KEY_ALIAS` | Key alias inside the keystore | required |
| `KEY_PASSWORD` | Password for that key | required |
| `PLAY_SERVICE_ACCOUNT_JSON` | Service-account JSON, pasted whole | optional — see below |

The names are exact — the workflow reads these and only these. The four signing
secrets carry no `ANDROID_` prefix, which is the mismatch that made the first
release attempt fail with "not set" against secrets that existed all along.

### Encoding the keystore

Must be one line with no wrapping, or the base64 decode in CI fails:

```bash
base64 -w0 upload-keystore.jks   # Linux
base64 -i upload-keystore.jks    # macOS
```

The values must match what's in your local `fittnes_tracker/android/key.properties`
(gitignored, and it should stay that way — CI regenerates it from these secrets
and deletes it afterwards).

### Service account for Play (to publish automatically)

Only needed to skip the manual upload described above. Worth doing: the manual
prerequisite is already satisfied for this app, so this is all that stands
between a tag push and a release appearing on the internal track.

1. Play Console → Setup → API access → link a Google Cloud project.
2. Create a service account in that project, then create a **JSON key** for it.
3. Back in Play Console, grant it access to this app with the
   *Release manager* role (or at minimum "Release to testing tracks" and
   "Release to production").
4. Paste the entire JSON file into `PLAY_SERVICE_ACCOUNT_JSON`.

Permissions can take a few minutes to propagate; a fresh service account often
fails its first run with a 401.

The JSON key never expires and works from anywhere, which is the weakness
`docs/security-medium-findings.md` §6 describes for the deploy key. The
workflow reads it in exactly one step, through `env:`, and hands it to a
script in this repository (see [The upload is our own
script](#the-upload-is-our-own-script)); that section also says what
replacing the key with Workload Identity would take.

## Running without Play API access

`PLAY_SERVICE_ACCOUNT_JSON` is optional. Without it the workflow still runs the
tests, builds and signs the bundle, and attaches it to the run as the
**app-release-aab** artifact — it just skips the upload, and says so in the run
summary rather than looking like it published. Download the artifact, upload it
in the Play Console, and paste the notes from `PLAY_NOTES.md` (English) and
`PLAY_NOTES.de.md` (German) into the release.

That's a working release path, not a broken one, and it's the right one while
the service account doesn't exist yet. It is also the only path for an app Play
has never seen: **Play refuses API uploads until one bundle has been uploaded
through the Console by hand.** `com.forgeform.app` has already had one, so that
prerequisite is behind us and the automated path is available as soon as the
secret is added — no change to the workflow, it starts publishing on its own.

One catch, and the run summary spells it out: a run that doesn't publish
records nothing, because nothing was burned. If you take the artifact and
upload it in the Console yourself, that `versionCode` **is** burned and the
repo has no idea. Record it by hand, or the next release will pick the same
number and be rejected:

```bash
git tag play/1.0.2+12 && git push origin play/1.0.2+12
```

and set `version: 1.0.2+12` in `pubspec.yaml`, renaming the `## Unreleased`
heading to `## 1.0.2+12` in both note files — exactly what the workflow would
have done.

## Troubleshooting

### `Version code N has already been used`

Play is refusing the upload because a bundle with that `versionCode` has
already reached it. Under the current workflow this should be impossible for a
run that publishes — the number comes from the `play/*` tags. It means one of:

- **The bundle was uploaded through the Console by hand** and nothing recorded
  it. Fix the record, then re-run:
  ```bash
  git tag play/1.0.2+12 && git push origin play/1.0.2+12
  ```
- **A publish succeeded but its stamping step failed.** The run will have gone
  red with an error that starts by saying the release shipped; do what it says.
- **The `play/*` tags weren't fetched.** Check that `actions/checkout` still
  has `fetch-depth: 0`; a shallow clone brings no tags, and the computed number
  falls back to `pubspec.yaml` + 1.

### `Repository secret ... is not set`

A secret of that exact name is not readable from this workflow. Nothing is
wrong with the triggers — the workflow runs fine on a manual dispatch; it just
has nothing to sign with. In Settings → Secrets and variables → Actions, check:

- **The name matches the table above exactly**, including case and prefix. A
  secret named something close but not identical is invisible to the workflow,
  which is what happened on the first attempt: the repository held
  `KEYSTORE_BASE64` while the workflow asked for `ANDROID_KEYSTORE_BASE64`.
- They are under **Secrets**, not **Variables** — separate tabs, and a value in
  the wrong one reads back as empty.
- They are **repository** secrets, not **environment** secrets. An environment
  secret is only visible to a job that declares `environment:`, which this job
  does not; it would read back empty here.
- The run was on this repository and not a fork. Secrets are never passed to
  workflow runs from a forked repository.

Repository secrets are available to every branch and tag, so where you run the
workflow from does not matter.

### The workflow doesn't run when I push to `main`

That's deliberate, not a fault: every upload permanently burns a `versionCode`
and testers see the build immediately, so releasing is an explicit act. Push a
`v*` tag, or use Actions → Android Release → Run workflow. `deploy.yml` is the
one that ships on every push to `main`, and it only ships the API.

### `Package not found` or `401` from the Play upload step

Either the app has never had a bundle uploaded through the Console by hand (see
"Running without Play API access"), or the service account's permissions
haven't propagated yet. A fresh service account often fails its first run.

### The run was green but nothing appeared on Play

Check the run summary. With no `PLAY_SERVICE_ACCOUNT_JSON` secret the workflow
builds and signs but does not upload, which is a warning rather than a failure
— the signed bundle is waiting in the run's artifacts.

### The upload step failed after `Committing the Edit` (`502`, `500`, `503`)

The upload to Play is two calls: the bundle goes into an *edit*, then the edit
is committed. If the log shows `Successfully uploaded 1 artifacts` and the
error comes after `Committing the Edit`, the bundle reached Play and the commit
got an answer nobody can read. Play may have applied the commit or may not.
The step's error then reads "The commit got no usable answer … Play may or may
not have taken versionCode N". (An error reading "Play refused to commit the
edit" is the other case: Play answered, the answer was no, and nothing was
committed.)
Look at the track in the Play Console (or **App bundle explorer**) before you
do anything else:

- **The versionCode is there.** It shipped and is burned. Record it by hand,
  exactly as the Record step would have done: push the `play/<version>` tag,
  set `version:` in `pubspec.yaml`, and rename `## Unreleased` to
  `## <version>` in both note files.
- **It isn't there.** Nothing was committed, so a re-run computes the same
  number and uploads again. If Play then answers `Version code N has already
  been used`, the first commit went through after all: record it as above.

See "A 502 from Play, and nowhere to put the bundle", below.

### `Changes cannot be sent for review automatically`

Play refused to commit the edit, so nothing was committed and the versionCode
is not used (check the track in the Console if in doubt). Run the workflow by
hand (**Actions → Android release → Run workflow**) with **Send for review
automatically** unticked. The release is then committed to the track but
waits, together with whatever else the Console is holding, until you open
**Publishing overview** and click **Send changes for review**. The run's
Summary says which of the two happened. See "Changes cannot be sent for
review automatically", below.

### `Artifact storage quota has been hit`

The repository's artifact storage is full, so every workflow's
`upload-artifact` step fails, `web.yml` included. Lowering a retention period
doesn't shrink artifacts already stored. Delete old ones (each run's page,
under **Artifacts**, or `gh api -X DELETE repos/<owner>/<repo>/actions/artifacts/<id>`).
An `app-release-aab` from a run that published is safe to delete, because Play
has the bundle. GitHub recalculates usage every 6 to 12 hours, so uploads
start working again some hours after the delete, not straight away.

### Out of disk space (`No space left on device`, `Failed to create parent directory`)

The runner's disk filled up during the build. Nothing was uploaded and no
`versionCode` was used, so fix it and run the workflow again; it computes the
same number. The **Free disk space** step logs `df -h /` before and after it
runs. If a build still runs out, compare those figures with the previous green
run, and add the next-largest unused toolchain to that step's list. See
"Running out of disk, and a summary that said it published", below.

### The build hangs after `Installing CMake 3.22.1`

That line is where webcrypto starts compiling BoringSSL for four ABIs. If the
log goes quiet there, look at the `[resources …]` lines the build step prints
every 30 s. Falling available memory and growing swap mean the runner is
short of memory; see "A heap bigger than the machine" below. The step gives up
after 45 minutes, and the Summary then says the version wasn't built. A run
that is left running past that point, or that GitHub shut down, uploaded
nothing, so run it again once the cause is fixed.

## Why the build number is CI's job

Written after three release runs built the same bundle and Play rejected two of
them. Line references are to the commit that introduced this section.

### What happened

On 21 August a release run succeeded. It built `1.0.2+11`, uploaded it to the
internal track, and published a three-bullet blurb about meal-template fixes.
That is the whole of the good news.

| Run | Version built | Outcome |
| --- | --- | --- |
| #5, Aug 21 18:08 | `1.0.2+11` | published to internal |
| #6, Aug 21 21:05 | `1.0.2+11` | `Version code 11 has already been used` |
| #7, Aug 22 15:59 | `1.0.2+11` | `Version code 11 has already been used` |

Between those runs, two more efforts landed on `main` — the Trainer Console
nutrition fixes and the Session Review filtering work. Both were released. Both
were rejected, each after a full ten-minute run: checkout, Java, Flutter, the
test suite, an R8 release build, a 97 MB bundle uploaded as an artifact, and
only then the one line from Play that mattered.

Nothing was broken. Every check passed, every test was green, the bundle was
signed correctly. The version is a string in a YAML file, so there was nothing
for the Dart analyzer or the compiler to disagree with, and no test can assert
against a number whose correctness is defined by a server at Google.

### The preflight step could not have caught it, by construction

That is the part worth sitting with, because the preflight step was written
*specifically* to catch release mistakes early, and it was thorough: it checked
that the version had a `+N`, that a `v*` tag matched it, that both note files
had a section for it, that the Play blurb fit in 500 characters, that all four
signing secrets existed, that the service-account JSON was really JSON.

Every one of those is a check of **the repo against itself**. The fact that
decided whether the upload would succeed — the set of `versionCode`s Google has
permanently burned — was never in the repo at all. The preflight step was
exhaustive within a boundary it did not know it had.

This generalises past releases: a validation step can only compare things it can
see. When correctness depends on state owned by something outside the process,
there are exactly two honest options — read that state, or record every
interaction with it locally so the record can be trusted as a proxy. Guessing,
or checking nine adjacent things very carefully, is not a third option.

We took the second. Every successful publish now pushes a `play/<version>` tag,
and preflight releases one above the highest of them:

```
play/1.0.2+12  play/1.0.2+13  play/1.0.3+14      ← what Play has taken
                                        │
                                        └── next release: 15
```

Querying the Play Developer API for the true highest `versionCode` was the
alternative, and it is strictly more correct: it also sees uploads made by hand
in the Console, which tags cannot. It was rejected for cost. It needs a
service-account JWT exchanged for an access token, an edit created and
abandoned on every run, and a network round-trip that can fail on a path where a
failure looks like a release failure. The tags are free, they live where the
release history already lives, and they cover the mistake that actually
happened. The one gap — a manual Console upload — is a documented two-line fix
above, and the run summary prints it whenever a run builds without publishing.

### The second bug, which nobody typed

There was a quieter failure underneath, and it is the more instructive one.

`CHANGELOG.md`'s `## 1.0.2+11` section held three bullets when run #5 published
it. By the time run #7 failed it held eleven. Over two days, three separate
pieces of work had been written into a section that was already on real users'
phones. `PLAY_NOTES.md` had the opposite problem: its `## 1.0.2+11` section was
never touched, so the store listing still described meal-template fixes while
the changelog claimed a Session Review overhaul under the same heading.

No one decided to do this. The heading was simply the newest one in the file,
which is exactly what "newest first" trains you to write under. The file gave
no signal — none is possible — that this particular heading had already shipped
and had become a historical record rather than a scratchpad.

So the fix is not "remember to add a new heading." It is to make the boundary
between *draft* and *published* something the process moves, not something a
person remembers:

```
   while you work        at publish time
   ──────────────        ───────────────
   ## Unreleased    ──►  ## 1.0.2+12     (renamed by the workflow, committed back)
                         ## 1.0.2+11     frozen; what those users have
                         ## 1.0.2+10     frozen
```

A published section no longer exists under the name anyone writes into, and the
name everyone writes into never has a version on it to make it look finished.

This also happens to be a stronger guard than the one it replaces. The old rule
— headings keyed to the exact full version — stopped a release *reusing* the
previous blurb, because a stale heading simply wouldn't be found. The new rule
stops that too (a published section has been renamed away), and additionally
stops the case the old rule allowed: writing new work into a heading that had
already gone out.

The `## Unreleased` convention is old and unglamorous, and there was a real
reason not to use it here — a section keyed to the exact version is a lovely,
self-evident guarantee. It stopped being available the moment CI started
computing the number, because a number invented at 16:04 cannot be in a heading
committed at 09:00. Automating one thing invalidated the mechanism protecting
another, and that connection was not obvious from either change on its own.

### The shape of the mistake

Three things worth carrying forward, none of them specific to Android:

1. **A number that must be unique against an external system should never be
   typed by a human.** The failure mode is not "someone was careless"; it is
   that the correct value is unknowable from where the person is standing.
2. **Validation is bounded by what it can observe.** Enumerate what a check
   step actually has access to before trusting it to be exhaustive — "the
   preflight covers releases" was true and useless.
3. **Append-only files with a live heading at the top get written into after
   they ship.** If a section becomes immutable at some moment, something
   automatic has to mark that moment. A convention that relies on noticing is
   not a convention.

And one operational note that falls out of the design: if the publish succeeds
but the stamp-back fails, the run goes **red with a message that begins by
saying the release shipped**. A green run that published and a red run that
published look nothing alike in a person's memory a week later, so the error
text carries the fact, not the exit code.

## Running out of disk, and a summary that said it published

Written after runs 41 and 42 (1.0.2+33, the release of PR #125, and a re-run
of the same commit) both went red in `bundleRelease` with `No space left on
device`, and the first one's summary said it had shipped.

### Out of disk

A GitHub-hosted `ubuntu-latest` runner starts with about 14 GB free on `/`, and
this job uses nearly all of it:
- the Flutter SDK and the pub cache;
- webcrypto's BoringSSL build, which `flutter test` needs on the host;
- Gradle's caches;
- the NDK and CMake that the native plugins pull in;
- media_kit's `libmpv` for four ABIs, unpacked and transformed once per ABI.

The runner's warning in the log said 81 MB were left when Gradle tried to
create one more transform directory.

The run four days earlier went green, and its log shows the build doing the
same work as run 42's:

| | Run 40 (green, 2 Oct) | Run 42 (red, 6 Oct) |
| --- | --- | --- |
| Flutter | 3.47.6 | 3.47.6 |
| NDK 27 installed during the build | yes | yes |
| media_kit `libmpv` jars, four ABIs | yes | yes |
| CMake 3.22.1 installed | yes | yes |
| `flutter test` | 952 tests | 1040 tests |
| `bundleRelease` | 626 s, a 120.7 MB bundle | 797 s, then out of disk |

Between the two commits no dependency, Gradle file or Android file changed.
Only `version:` in `pubspec.yaml` and `tool/translations_de.json` (a source
file, not an asset) did. A re-run of the same commit failing the same way rules
out a one-off bad runner. The inputs were the same and the room was not: the
free space on the image moves with every image update, and the job had been
running close enough to the edge that an ordinary week's drift tipped it over.
That kind of failure gives no warning. Every run passes until one doesn't, and
the one that doesn't is not the one that changed.

The image also carries toolchains this job never touches: .NET, GHC, Swift,
Boost, PowerShell, Chromium, Julia, and the CodeQL, PyPy, Go and Ruby tool
caches, along with pre-pulled Docker images. Together they are well over 10 GB.
The **Free disk space** step removes them before Java and Flutter are set up.
What it deliberately keeps: the Android SDK (with the NDK and CMake the build
needs), Java and the Flutter tool cache, all of which the steps after it
install into or read from. It prints `df -h /` before and after, so the next
time the margin shrinks, the log shows by how much rather than leaving it to
be inferred from a stack trace.

It sits after the preflight on purpose. A release with a missing secret should
still fail in seconds, not after a cleanup.

If the margin ever runs out again, the before-and-after figures will say by how
much. The next candidates are the NDK versions preinstalled under
`/usr/local/lib/android/sdk/ndk/`: this build installs NDK 27 itself and uses
none of the others.

### A heap bigger than the machine

With the disk fixed, runs 43 and 44 got past the point where 41 and 42 had
died and then stopped somewhere new. Both went silent straight after
`Installing CMake 3.22.1`:
- run 43's runner was shut down seven minutes later, which is also why even its
  `if: always()` steps were skipped;
- run 44 was still silent fifty minutes later.

The line after that one is webcrypto's native build: BoringSSL compiled with
clang, once for each of four ABIs. Run 40 finished the same work in about four
minutes.

The repository is private, and GitHub's standard `ubuntu-latest` runner for a
private repository is the small one: about 7 GB of RAM and 2 cores, against
16 GB and 4 for a public one. Every phase of runs 42 to 44 took about twice as
long as run 40's, which fits that machine (or a slow one of it).
`android/gradle.properties` says `-Xmx8G`. That is fine on a developer's
laptop and wrong on this runner, for two reasons:
- A JVM with an 8 GB ceiling grows toward it before it bothers to collect
  garbage. On a 7 GB machine, that growth is swap.
- The Kotlin daemon is a second JVM, and with no `kotlin.daemon.jvmargs` of
  its own it inherits the same ceiling.

Two heaps allowed 8 GB each, plus clang jobs on top, on a 7 GB machine. The
result is a build that crawls until something gives (run 44), or a runner
that stops answering and is shut down (run 43). `-XX:+HeapDumpOnOutOfMemoryError`
adds one more hazard: on an OOM it writes a heap dump the size of the heap to
the disk the previous fix had just freed.

The **Size Gradle for the runner** step writes `~/.gradle/gradle.properties`,
which Gradle reads *over* the project's file, so the change applies to CI only:

| Setting | Value | Why |
| --- | --- | --- |
| `org.gradle.jvmargs` | `-Xmx3g -XX:MaxMetaspaceSize=1g` | the Gradle daemon stays well inside the machine; no heap dump |
| `kotlin.daemon.jvmargs` | `-Xmx1536m` | the second JVM gets its own, smaller limit instead of inheriting 8 GB |
| `org.gradle.workers.max` | `2` | one worker per core |

That leaves about 2.5 GB for clang, ninja and the system.

The same release also gave the build step `timeout-minutes: 45` and a
sampler. A green build takes about 11 minutes. Without a limit, a hung build
holds the job for GitHub's default of six hours, and the cleanup and Summary
wait with it. With one, the step fails, and the `always()` steps remove the
signing material and report that nothing was built. The sampler logs memory,
swap and free disk every 30 seconds while Gradle runs.

This explanation is the best fit for the evidence, not a measurement: none of
runs 41 to 44 recorded memory. The sampler is there so that the next run
confirms it or rules it out. If its numbers show memory was never short, the
sizing step comes back out and the samples point at the real cause.

The general lesson is that a build setting is sized for a machine, and CI
runs on a different machine from the one the setting was written on. A memory
limit that exceeds physical RAM fails no check and passes until the day the
build's peak meets the machine's limit. The symptom is not an error at all. The
build goes quiet, and the log says nothing about memory because nothing was
measuring it.

### A runner with no swap

Run 65 (16 November 2026, the first after [Flutter was pinned](#flutter-is-pinned))
got through Gradle's version checks and seven minutes of building, then
ended with `The runner has received a shutdown signal` and
`The operation was canceled.`. As in run 43, even the `if: always()` steps
were skipped. This time the sampler had something to say:

```
[resources 15:55:36] mem 5542/7775 MB used, 2232 available; swap 0/0 MB
[resources 15:57:36] mem 6262/7775 MB used, 1512 available; swap 0/0 MB
[resources 15:58:06] mem 6562/7775 MB used, 1212 available; swap 0/0 MB
15:58:33 ##[error]The runner has received a shutdown signal.
```

Run 64, half an hour earlier, had printed `Swap: 3071` in the same header.
Run 65 printed `Swap: 0`, on a different disk layout (`/dev/mapper/cow-root`
instead of `/dev/root`). `ubuntu-latest` is a pool of machines, not one, and
two images in that pool differ by 3 GB of swap. The sizing in the table above
was proven only on machines that had it: with the Gradle daemon (3 GB heap,
up to 1 GB metaspace) and the Kotlin daemon (1.5 GB) near their limits,
there is about 1.5 GB left for the native toolchain, the OS and the runner
agent itself. When that runs out with no swap, something gets killed, and on
these runners that ends the job.

The **Make sure the runner has swap** step runs just before the build. If
the runner has less than 3 GB of swap, it creates a 4 GB swap file at
`/ci-swapfile`. The free-disk step leaves more than 30 GB free, so the disk
can spare it. Swap is slow, but it is only touched at the peak, and a slow
peak beats a dead runner. If the file can't be made, the step warns and
carries on, because a runner that can't swap may still build.

Lowering the heaps further was the alternative. It would be paid for on
every runner, including the ones with swap, and R8 runs inside the Gradle
daemon on this app's whole release build, so a smaller heap risks an
`OutOfMemoryError` from R8 instead of a shutdown. Adding swap costs a second
on the runners that need it and nothing on the others.

The earlier section ended by saying its explanation was a best fit, not a
measurement, and that the sampler would confirm or rule it out. Run 65
confirms it, and adds the part that explains why the same settings passed
before: memory is a property of the runner as well as of the build, and
"`ubuntu-latest`" doesn't promise the same runner each time. Whatever a job
assumes about its machine has to be either checked or made true at the start
of the job. This step makes it true.

### A summary that read the plan, not the result

The Summary step decided what to write from `steps.preflight.outputs.publish`,
which says whether the run *intends* to publish, because it has a service
account. It runs `if: always()`, so it also ran after the failed build, saw
`publish == 'true'`, and wrote "Published **1.0.2+33** to the `internal`
track." Nothing had been published. The summary is what a person reads a week
later to answer "did 33 go out?", so a wrong answer there costs more than no
summary at all.

The step now reads what each step did:

| Build | Publish | Summary says |
| --- | --- | --- |
| failed or never ran | — | *not built*: nothing uploaded, versionCode unused, run it again |
| success | success | *Published* to the track |
| success | failed | *built, upload failed*: check the Console before re-running, since Play may have taken it |
| success | skipped (no service account) | *built, not published*, as before |

Both mistakes have the same shape. A step that runs `if: always()` runs after
failures as well, so anything it reports has to come from the outcomes of the
steps before it (`steps.<id>.outcome`), never from inputs that only describe
what the run set out to do.

## A 502 from Play, and nowhere to put the bundle

Written after run 45 (1.0.2+33 again). It was the first run since the disk and
memory fixes above to get through the build, and it still went red.

### What the log said

```
Uploading fittnes_tracker/build/app/outputs/bundle/release/app-release.aab
Successfully uploaded 1 artifacts
Committing the Edit
##[error]<!DOCTYPE html> … Error 502 (Server Error)!!1 … Please try again in 30 seconds.
```

then, from the next step:

```
##[error]Failed to CreateArtifact: Artifact storage quota has been hit.
```

These are two separate failures, and neither one is in the build.

**The 502** came from Google, four minutes after the commit call was sent.
`r0adkll/upload-google-play` uploads the bundle into an *edit*, which is Play's
draft of a change, and then commits the edit. The upload got a clear yes. The
commit got a gateway error, and a gateway error says nothing about whether the
server behind it finished the work. So the run cannot know whether 1.0.2+33 is
on the internal track. Nothing in the repo can know either: the `play/*` tags
record what a run *saw* succeed. Only the Play Console can answer, which is
why the summary for this case has always said to look there before re-running.
That advice was right, and still is. What was wrong was the sentence above it.

The Console answered: **1.0.2+33 was on the internal track.** The commit had
gone through and only its answer was lost. So a red run had shipped a release,
and versionCode 33 was burned with nothing in the repo recording it. Had
anyone re-run the workflow on the strength of the red X, it would have
computed 33 again, built for eleven minutes and been rejected with
`Version code 33 has already been used`. It was recorded by hand, exactly as
the Record step would have done it: `play/1.0.2+33` on `bec7e2b`, the commit
the run built, then `version: 1.0.2+33` in `pubspec.yaml` and the two
`## Unreleased` headings renamed. The CHANGELOG entry for this fix went under
a new `## Unreleased`, because it wasn't in that build.

**The quota.** The summary said "The bundle is attached as
**app-release-aab**". It wasn't: the artifact step had just failed. This is
the mistake the previous section describes, made again in a branch that
section didn't reach. The publish outcome was read correctly, but the sentence
about the bundle came from what the step was *meant* to do. Now the Summary
reads `steps.artifact.outcome` and says the bundle is missing when it is.

### Why storage was full

| Artifact | Size | Kept | Uploaded |
| --- | --- | --- | --- |
| `app-release-aab` | 120 MB | 30 days | every release run, `if: always()` |
| `trainer-console-web` | 26 MB | 14 days | every push to `main` and every PR run |

Five releases between 24 September and 2 October left about 600 MB of bundles,
on their own. A private repository on GitHub Free gets 500 MB of artifact
storage, and 1 GB on Pro. The web bundle filled the rest. Once the store was
full, every upload failed: web CI went red on 5 October and stayed red. The
web artifact is uploaded *before* the end-to-end tests, so those tests have
not run since.

None of the stored bundles was needed. A published bundle is on Play, where
it is kept for good. The run's copy matters only when Play doesn't have it:
when there is no service account, or when the upload failed. So:

- The release workflow attaches the bundle only when the build succeeded and
  the publish did not, and keeps it for 7 days. A week is enough to upload it
  by hand or decide to re-run, and a re-run builds the same thing again.
- `web.yml` uploads `trainer-console-web` only on pushes to `main`, and keeps
  it for 3 days. A host would deploy the latest `main`. A PR build was never
  going to be deployed, and every PR run still builds and tests the bundle.
  (Since November 2026 it uploads no artifact at all: on `main` it pushes the
  bundle to GHCR as an image for Dokploy, and prunes that package to its last
  five versions, because a private package counts against the same storage.
  See `docs/web-hosting-dokploy.md`.)

The bundles already stored stay until they expire, which for the last of them
is 1 November. Delete them by hand (see Troubleshooting) to free the store
now.

### What wasn't changed

**No automatic retry of the commit.** Re-running the action would start a new
edit and upload the same versionCode again. If the first commit had in fact
gone through, Play would reject the retry with `Version code 33 has already
been used`. That rejection is harmless, but it is also exactly what you get
from re-running the workflow by hand, minus the eleven-minute build. Run 45 is
the proof: its commit *had* gone through, so an automatic retry would only
have added a second, more confusing error. A retry inside the job would make
one rare 502 a little cheaper, at the cost of a second path through the step
that is hard to read when it fails. It wasn't worth it.

**The `track` input** is deprecated in favour of `tracks`, according to the
action's warning. It still works and wasn't part of this failure, so it was
left as it is.

### The shape of the mistake

A failed call is not the same as a call that didn't happen. When the answer
is lost, as with a 502 from a gateway, a timeout or a dropped connection, the
work behind it may well be done, and only the system that did it can say so.
Here the red X meant "the answer was lost", not "nothing shipped". A step
that reports on it has to point at that system, not guess.

An artifact upload looks free, and it is free until storage runs out. Then
every workflow in the repository fails at once, including ones that have
nothing to do with the workflow that filled the store. When you upload
something, ask who will download it and when. If the answer is "only when
something else failed", the upload's `if:` should say exactly that.

## Optimisation 0%: one library's rule, applied to the whole app

In October 2026 the Play Console put a "Needs attention" card on release
1.0.2: *DEX code optimisation is below our threshold — Optimisation (0%)*,
fix by February 2027. Play now scores every bundle with more than 10 MB of
compiled code on three things R8 does — shrinking (removing unused code),
obfuscation (renaming it) and optimisation (rewriting it: inlining, removing
dead branches, merging classes) — and an app under 25% on any of them may lose
store visibility.

### Why it looked impossible

The release build had run R8 all along: `isMinifyEnabled = true` and
`isShrinkResources = true` in `android/app/build.gradle.kts`, and the Flutter
Gradle plugin adds `proguard-android-optimize.txt`, the default rules file
that *allows* optimisation. CI even uploads `mapping.txt` to Play. Shrinking
and obfuscation passed. Only optimisation read zero — not low, zero.

A score of exactly zero is the signature of a switch, not of a weak setting.
R8 has three global switches, `-dontshrink`, `-dontobfuscate` and
`-dontoptimize`, and the rules it reads are not only the app's. Every Android
library (AAR) may carry a `proguard.txt` of *consumer rules*, and AGP merges
all of them into the app's configuration without saying so. A `-keep` there is
scoped to whatever it names; a global switch is not scoped to anything. One
library writing `-dontoptimize` turns optimisation off for every class in the
app.

### Finding the line

None of the repo's own files contained it, and neither did any Flutter plugin
in `pubspec.lock` (every hosted package was downloaded and searched). The
Maven libraries those plugins depend on were next. RevenueCat's
`purchases-hybrid-common:18.1.0`, which `purchases_flutter` uses, depends on
`com.revenuecat.purchases:purchases-store-amazon:10.2.0`, whose whole
`proguard.txt` is:

```
-dontwarn com.amazon.**
-keep class com.amazon.** {*;}
-keepattributes *Annotation*
-dontoptimize
```

The first three lines are about Amazon's SDK. The fourth is about everyone.

### The fix, and why exclusion

ForgeForm sells only on Google Play: nothing in `lib/` or `android/`
configures RevenueCat for the Amazon store. The module holds one class,
`AmazonConfiguration` (and its builder), and is the only thing that pulls in
the Amazon Appstore SDK. Neither RevenueCat's core library nor the hybrid
bridge refers to `AmazonConfiguration`; the core's own Amazon billing code
refers only to `com.amazon.**`, which its consumer rules already
`-dontwarn`, and is loaded only when the app is configured for the Amazon
store. So `build.gradle.kts` excludes the module from every configuration,
and the rule leaves with it.

The alternative was to keep the module and tell AGP to ignore its consumer
rules. Newer AGP versions have a DSL for that, but this project deliberately
stays on AGP 8.13 (see `settings.gradle.kts`), and ignoring
the file would also drop its legitimate `-keep class com.amazon.**`, keeping a
library in the build only to strip its instructions. If the app ever sells on
the Amazon Appstore, the exclusion has to go, and the `-dontoptimize` problem
with it has to be solved by ignoring that library's rules instead.

### What turning optimisation on can break

Optimisation changes code that worked unoptimised. The risk is code that finds
classes, methods or fields by name at runtime (reflection, JSON mappers such as
Gson, JNI) without a keep rule naming them: R8 may inline, merge or remove what
it can't see being used. Most libraries ship the keep rules they need, but some
only ever ran unoptimised in this app. So the first release with this change
gets a device pass over everything native: a purchase and a restore, a
scheduled notification, a chat push, background sync, video playback and the
barcode scanner. Check it in two places:

```bash
# The Amazon module and SDK are gone
./gradlew :app:dependencies --configuration releaseRuntimeClasspath | grep -i amazon

# The scores Play reads (AGP 8.10+ writes them into the bundle)
unzip -p build/app/outputs/bundle/release/app-release.aab \
  BUNDLE-METADATA/com.android.tools/r8.json
```

To see every rule R8 actually used, add `-printconfiguration build/r8-config.txt`
to an `android/app/proguard-rules.pro` (the Flutter plugin picks the file up
when it exists) and search the output for `-dont`.

### The shape of the mistake

Nobody wrote the line that broke this, and nothing in the repo showed it. A
dependency's build configuration is part of your build configuration, and it
arrives without a diff. The compiler had nothing to say, because unoptimised
code is correct code. The tests had nothing to say either, because they don't
run against an R8 build. The only signal was a score computed by the store,
months after the dependency came in.

When a setting you have turned on has no effect, look for a switch further
down the tree before you tune the setting. With R8, that means reading the
merged configuration, not your own `proguard-rules.pro`.

## 16 KB pages: a library nobody chose the NDK for

In November 2026 the Play Console showed ForgeForm under *Policy status*: **"App
must support 16 KB memory page sizes"**, enforced from 1 Nov 2025, with "You
won't be able to release app updates". Android 15 lets a device run with 16 KB
memory pages instead of 4 KB, and a native library whose ELF `LOAD` segments
are aligned to 4 KB can't be mapped on such a device: the app crashes the
moment it loads the library. Play now refuses any update to an app targeting
Android 15+ that ships one.

### Who builds the native code

A Flutter Android bundle carries native code from three kinds of source, and
they fail this rule in different ways:

| Source | Example in ForgeForm | Aligned by |
|--------|----------------------|------------|
| The Flutter engine and the app's AOT snapshot | `libflutter.so`, `libapp.so` | Flutter itself (current stable is fine) |
| A prebuilt `.so` inside a plugin's dependency | `libmpv.so` (media_kit), `libsqlite3.so`, CameraX, ML Kit, DataStore | whoever published the AAR or JAR |
| C compiled during *our* Gradle build | `libwebcrypto.so` (webcrypto 0.5.8 builds BoringSSL with CMake) | **the NDK our build picks** |

The first two are out of our hands except by upgrading. The prebuilt ones
that could be fetched were checked with `readelf -lW` and were already at
`0x4000`: libmpv-android-video 1.1.7 and sqlite3-native-library 3.50.3+1.

The third row is the one that broke. The NDK linker decides a library's page
alignment. NDK r28 and later link for 16 KB by default; r27 links for 4 KB
unless the build passes `-Wl,-z,max-page-size=16384` or
`ANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES`. webcrypto's `android/build.gradle`
pins no `ndkVersion` and passes neither flag, so it gets whatever AGP defaults
to, and AGP 8.13 defaults to r27.

Flutter's template sets `ndkVersion = flutter.ndkVersion` (r28.2 on current
stable) in the *app*. Ours didn't, so the app was on AGP's default too, but
that alone would not have helped: the Flutter Gradle plugin does not push the
app's NDK onto plugin projects. It only warns when a plugin asks for a *newer*
one than the app. A plugin that asks for nothing builds with AGP's default,
silently.

### Why nothing said so

Nothing in the build is wrong by any measure the build has. A 4 KB-aligned
library is a valid library, it runs on every phone in a 4 KB configuration
(all of them in the field, at the time), the bundle signs, uploads and installs.
The only party that checks is Play, and Play checks after the upload, and then
only as a policy notice on the Console rather than as a failed run. The
release workflow's summary would have said "Published" to the internal track
for every one of these builds.

### The fix

- `android/app/build.gradle.kts` sets `ndkVersion = flutter.ndkVersion`, so the
  NDK follows the Flutter release instead of AGP's default.
- `android/build.gradle.kts` copies the app's NDK onto every plugin project, in
  the same `afterEvaluate` pass that already forces their `compileSdk`. That
  covers webcrypto and any later plugin that compiles C, without a list of
  names to keep in sync. Copying beats `-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES`
  passed to one plugin: the flag would fix webcrypto and leave the next CMake
  plugin to rediscover all this. It also means only one NDK is downloaded on
  the runner, which matters at the disk margins this job runs on.
- The **Build app bundle** step now unzips the bundle's `base/lib/arm64-v8a` and
  `base/lib/x86_64` libraries after the build and fails, naming the library, if
  any `LOAD` segment is aligned below 16 KB. It also fails if it finds no
  libraries at all, since a check that matches nothing passes everything. It
  fails the *build* step on purpose: a bundle Play will refuse is not a
  deliverable, so it should not be attached to the run either, and the Summary
  already reports a failed build as "not built" with the versionCode unused.
  Only 64-bit ABIs are checked because the requirement is theirs; 32-bit
  devices don't use 16 KB pages.

The check is also what verifies the fix: this change was written in a session
with no Flutter or Android SDK, and Google's Maven was unreachable from it, so
the CameraX, ML Kit and DataStore libraries were not inspected by hand. Their
current versions are documented as 16 KB-ready; if one isn't, the next release
run names it.

### After the build passes

The Console notice is about the **production** track: "Your latest
production release does not support 16 KB". The workflow publishes to
internal only, so the notice stays until a build from this change is promoted
to production in the Console. The *App bundle explorer* shows per bundle
whether Play considers it 16 KB compatible.

### The shape of the mistake

A default chosen by nobody. The app didn't pick r27 and neither did
webcrypto; AGP picked it because both left the field empty, and an empty field
is a decision that changes whenever AGP does. Any setting that decides what
ends up in a shipped binary (an NDK, a compileSdk, a linker flag) should be
set once, where the build can see it, and then checked against what the store
will check, because the store is the first thing that will.

## A 504 from GitHub while Gradle configures

The first release run after the 16 KB fix failed at minute four, before
anything was compiled:

```
Build file '.../media_kit_libs_android_video-1.3.8/android/build.gradle' line: 83
A problem occurred evaluating project ':media_kit_libs_android_video'.
> Server returned HTTP response code: 504 for URL:
  https://github.com/media-kit/libmpv-android-video-build/releases/download/v1.1.7/default-arm64-v8a.jar
```

### Where the download happens

media_kit plays video through libmpv, which is not on any Maven repository.
Its Android plugin fetches four prebuilt jars (one per ABI) from a GitHub
release, and it does it in an odd place: the `downloadDependencies` task's
*configuration* block, which Gradle runs while it evaluates the project, on
every build, before any task is chosen. The download is a bare
`new URL(url).openStream()`, so one attempt with no retry and no timeout. GitHub's
release downloads redirect to a CDN that answers a 504 now and then, and
when it did, Gradle could not even finish reading the build scripts. Earlier
runs had simply been lucky. Testing this fix from a cloud session met the same
504s several times in a row, on the same URLs, so it is not rare.

Nothing in our code could catch this. The failure is inside a third-party
build script, it is not a compile or test error, and a re-run usually passes,
which is exactly what makes it easy to leave alone until a release is urgent.

### The fix

The plugin looks before it downloads: when
`$buildDir/v1.1.7/<abi>.jar` already exists and its MD5 matches, it copies it
and goes no further. So the workflow's new **Fetch media_kit's libmpv** step,
run right after `flutter pub get`, puts the jars there first:

- It finds the plugin through `.dart_tool/package_config.json` and reads the
  URLs, checksums and file names out of the plugin's own `build.gradle`. A
  media_kit upgrade that moves to libmpv 1.1.8 fetches 1.1.8; there is no
  second copy of the version to forget.
- It downloads with `curl --retry 8 --retry-all-errors --retry-delay 15`, about
  two minutes of patience per file, and checks each MD5 with `md5sum -c`.
  A file that downloads but doesn't match fails the step, as it would have
  failed the plugin.
- It writes to `build/media_kit_libs_android_video/`, because the root
  `android/build.gradle.kts` moves every plugin's `buildDir` to
  `build/<project name>`. If that ever changes, the plugin finds nothing,
  downloads for itself, and the build works as it did before.
- If the parse finds no download lines (the plugin rewrote its script), the step
  only warns. The plugin still downloads for itself, so a release isn't
  blocked by a change in how it is written; it just loses the retries
  until this step is updated.

Rejected: patching the plugin's script in the pub cache (it changes on every
upgrade, and an edit to a cached package is invisible to anyone reading the
repo), vendoring the jars (about 60 MB of binaries in a private repo's
history), and re-running the workflow on failure (a re-run is a new
versionCode computation and a 4-minute wait, and it hides the cause).

### Then the Gradle wrapper, from the same CDN

The run after that fix failed 12 seconds into the build, one step earlier:

```
Exception in thread "main" java.io.IOException: Server returned HTTP response code: 504 for URL:
  https://github.com/gradle/gradle-distributions/releases/download/v8.14.5/gradle-8.14.5-all.zip
	at org.gradle.wrapper.Download.downloadInternal(Download.java:58)
```

`gradle-wrapper.properties` names `services.gradle.org`, which now redirects
to a GitHub release, so the wrapper's download meets the same 504s. The
wrapper retries only a zip that fails to unpack, not a download that fails.
It runs before any build script, so nothing in Gradle can wrap it.

It does look before it downloads (`Install.fetchDistribution` in Gradle's
wrapper): if
`~/.gradle/wrapper/dists/<zip name without .zip>/<hash>/<zip name>` is a file,
it unpacks that. `<hash>` is `PathAssembler.getHash`: the MD5 of the
`distributionUrl`, read as an unsigned number and written in base 36. The new
**Fetch the Gradle distribution** step reads the URL from
`gradle-wrapper.properties`, computes that folder name with a few lines of
Python, and downloads the zip there with the same `curl` retries. The
download goes to `<zip>.part` and is renamed only once complete, so a
failed fetch never leaves a half-written zip for the wrapper to trust. The
folder-name computation was checked against Java's
`BigInteger(1, md5).toString(36)` for the current URL. If Gradle ever names
the folder differently, the wrapper finds nothing there and downloads for
itself, which is today's behaviour, not a failure.

Rejected: `gradle/actions/setup-gradle`, whose cache helps the second run
but whose first download is still the wrapper's single attempt, and pointing
`distributionUrl` at a mirror, which would trade GitHub's CDN for a host
nobody here controls.

### The shape of the mistake

A build that reaches the network has one more way to fail than its code
does, and the default HTTP call in a build script makes one attempt. Every
fetch a build does (a dependency, a binary, a model file) needs either a cache
or retries, and when the fetch is in someone else's script, the place to add
them is in front of it: fill the cache it already checks.

## Changes cannot be sent for review automatically

With the 16 KB fix built and both downloads retried, the next run got all the
way to Play and was refused at the commit:

```
Changes cannot be sent for review automatically. Please set the query
parameter changesNotSentForReview to true. Once committed, the changes in this
edit can be sent for review from the Google Play Console UI.
```

### What Play is saying

An edit commit normally sends its changes for review straight away. Play
won't do that while the app has other changes waiting for a person to send
them from **Publishing overview**: a policy issue being resolved (the 16 KB
notice was open), a rejected update, or Console edits nobody sent. In that
state the API accepts an edit only with `changesNotSentForReview=true`, which
commits it and adds it to the waiting pile. Someone then sends the whole pile
from the Console. Without the flag the commit is refused outright, so the
bundle uploaded into that edit is discarded and its versionCode is not used.

### The fix, and why not always

The upload step takes the flag as `changesNotSentForReview` (at the time an
input of `r0adkll/upload-google-play`; now a query parameter the workflow's
own script adds to the commit). The workflow's manual run now has a **Send for review automatically** checkbox,
ticked by default. Unticking it sets the flag.

Setting it on every run was rejected. It would turn each internal release,
which today reaches testers within minutes and with nobody touching the
Console, into one that waits for a click, every time, to cover a state the
app is in only occasionally. Retrying the commit with the flag after a
refusal was rejected too. The action can't do it, and doing it silently would
leave a release looking published while nobody gets it.

Two details in the expression:

- A tag push has no `inputs`, and GitHub's expression language compares
  `null == false` as true (both convert to 0). So the flag is
  `github.event_name == 'workflow_dispatch' && !inputs.send_for_review`, never
  `inputs.send_for_review == false`, which would have held every tag release
  back from review.
- The Summary reads the same expression. A run that commits without sending
  says "not sent for review" and where to click, rather than "Published", for
  the same reason the Summary already reads outcomes rather than intentions:
  a release that reached Play and reached nobody is not published.

The Record step still runs on such a run, and should: the edit is committed,
so the versionCode is burned whether or not anyone has sent it yet.

## The upload is our own script

Issue #201. Until November 2026 the bundle was uploaded by
`r0adkll/upload-google-play`, a community action, and Flutter was installed by
`subosito/flutter-action`, another one. Both ran in the one job that decodes
the upload keystore to disk and holds the Play service-account JSON.

### What was wrong with a pinned action

`docs/security-medium-findings.md` §1 pinned every action to a commit, which
stops a tag being moved to new code. It ended with a sentence about what
pinning doesn't do: the code at that commit was still written by someone else,
is a few thousand lines of bundled JavaScript nobody here has read, and was
handed the one credential that can publish the app to every user. A release
key is the thing a supply-chain attack is *for*. And a setup action in the
same job needs no secret passed to it: a step that runs before the keystore
is restored can leave anything on the `PATH` for the steps that run after.

Nothing reported this, because nothing was failing. The run was green and the
releases arrived.

### What it is now

Two scripts in `.github/scripts/`, and no `uses:` in the workflow except
GitHub's own `actions/*` (checkout, setup-java, upload-artifact).
`InfrastructureFilesTests` fails if another appears.

**`install-flutter.sh`** asks Flutter's release list
(`storage.googleapis.com/flutter_infra_release`) for the stable archive of the
version the workflow names (see [Flutter is pinned](#flutter-is-pinned)),
downloads it with retries, checks it against the SHA-256 the list
names, unpacks it into `$RUNNER_TEMP` and adds it to `GITHUB_PATH`. It is the
install the Flutter documentation describes. There is no cache, so a release
spends about a minute more; a release is rare, and a cache is one more thing
restored into the job from outside.

**`play-publish.sh`** makes the same five calls the action made, with `curl`:

| | Call | What a failure means |
|---|---|---|
| 1 | sign in: a claim signed with the service account's key, swapped for a token | nothing uploaded |
| 2 | `POST …/edits` | nothing uploaded |
| 3 | `POST /upload/…/edits/{id}/bundles`, then the R8 mapping for that versionCode | edit not committed: nothing shipped, versionCode not used |
| 4 | `PUT …/edits/{id}/tracks/{track}`: status, versionCode, one note per `whatsnew-<locale>` file | same |
| 5 | `POST …/edits/{id}:commit` (`?changesNotSentForReview=true` when unticked) | **depends on the answer** |

Signing needs no library. A service account's token request is a JSON claim
(who, which scope, for the next ten minutes), base64url-encoded and signed
with RSA-SHA256, which is one `openssl dgst -sha256 -sign`. The private key
goes from the secret to openssl through a pipe and is never written to disk;
the access token is masked in the log before its first use.

Everything the old step was given is carried over, and every value reaches
the script through `env:`:

| Old input | Now |
|---|---|
| `serviceAccountJsonPlainText` | `PLAY_SERVICE_ACCOUNT_JSON` |
| `packageName`, `releaseFiles`, `mappingFile` | `PLAY_PACKAGE`, `PLAY_BUNDLE`, `PLAY_MAPPING` |
| `track`, `status` | `PLAY_TRACK`, `PLAY_STATUS` |
| `whatsNewDirectory` | `PLAY_NOTES_DIR` (same `whatsnew-<locale>` files the preflight writes) |
| `changesNotSentForReview` | `PLAY_NOT_SENT_FOR_REVIEW`, the same expression |
| release name (not set) | still not set: Play names the release after the version |

One input changed: `status` no longer offers `inProgress`. A staged rollout
needs a user fraction, the workflow never had an input for one, and the
action refused the combination. The option was a choice that could only
fail.

### The commit is still sent once, and now says which failure it was

The step keeps the two log lines the troubleshooting above keys on,
`Successfully uploaded 1 artifacts` and `Committing the Edit`, and keeps the
decision from "A 502 from Play": the commit is never retried.

What it adds is a distinction the action couldn't make. Its error for run 45
was a page of HTML. The script sorts the commit's answer into two kinds:

- **4xx**: Play read the request and said no (for example "Changes cannot be
  sent for review automatically"). Nothing was committed. The error prints
  Play's reason and says the versionCode is not used.
- **anything else** (a 5xx, a timeout, a dropped connection): no usable
  answer. The error says Play may or may not have the release and to look in
  the Console.

The steps around it are unchanged and still read `steps.publish.outcome`:
Record runs only after a success, the bundle is attached only when the
publish didn't succeed, and the Summary says which happened.

### How it was tested, and what wasn't

A real publish can't be rehearsed: every upload burns a versionCode. So
`play-publish.test.sh` runs the script end to end against `fake-play.py`, a
standard-library stand-in for the sign-in and Play endpoints, with a
throwaway RSA key. The fake checks what Google checks and the script could
get wrong: it verifies the claim's signature with the public key, its scope,
audience and times, the bearer token on every call, and that a track can't be
set before a bundle is in the edit. The test covers a release, the
not-sent-for-review commit, a draft on another track, a 502 at the commit, a
dropped connection at the commit (both: one commit call, "may or may not"), a
400 at the commit ("Nothing was committed"), a refused bundle (no commit
call, no `Committing the Edit` line), a key Google doesn't know, a private
key that isn't one, and `inProgress`. `api.yml` runs it on every push; it
takes a few seconds.

Also run: `install-flutter.sh` for real (download, checksum, `flutter
--version`), the workflow's preflight step against the repository, and a YAML
parse of the workflow.

**Not verified: a real release.** The fake is written from Google's API
reference, and it would agree with the script about any misreading of that
reference. The first real run is the test of the URLs, of the 120 MB upload
as one streamed request, and of Play's own error bodies. If it fails before
`Committing the Edit`, nothing shipped and the run can simply be repeated
after a fix; reverting the commit that introduced this section brings the
old step back.

### The first real run: a key Google doesn't hold

Run 66 (16 November 2026) was the first time the script reached the real
Google. It built the bundle and stopped at step 1:

```
Google refused the service account (HTTP 400): Invalid JWT Signature.. Nothing was uploaded.
```

That message has two possible causes. One is the script signing the claim
wrongly. The other is a correctly signed claim from a key Google no longer
holds for that account. The self-test already rules out the first: the fake
verifies every claim's RS256 signature, audience, scope and lifetime with the
public half of a throwaway key. The script's sign-in was also checked on its
own with PyJWT against a fresh key, and the token decoded and verified. So
what Google rejected was the key in `PLAY_SERVICE_ACCOUNT_JSON`. Google answers
`Invalid JWT Signature` when the key id in the file has been deleted,
disabled or expired on the service account (an organisation policy can make
keys expire), or when the secret holds an older key's file.

Here it was deleted. On 12 November 2026, moving `deploy.yml` to Workload
Identity, both keys of `github-actions@fittnes-tracker-40c81.iam.gserviceaccount.com`
were deleted (`docs/security-medium-findings.md` §6, "How it went"). That
account was also the one Play knew this workflow as, and
`PLAY_SERVICE_ACCOUNT_JSON` held one of its keys. Run 63 published on
9 November, the keys went on the 12th, and run 66 was the first release
after. Nothing connected the two: the deploy doc listed `GCP_SA_KEY` as the
secret to retire, and a GitHub secret can't be read back to see which
account's key it holds. Play Console's **Users and permissions** page can
answer that, because it lists the service accounts it grants access to.

The fix is a key that does only this job, not a new key for
`github-actions@`, which can also deploy the API and was made keyless on
purpose:

1. In the Google Cloud project, create a service account `play-publisher`
   and grant it **no** project roles. Publishing needs nothing in Google
   Cloud; its rights live in Play Console.
2. On its **Keys** tab, add a JSON key.
3. In Play Console, under **Users and permissions**, invite the account's
   email and give it this app with "Release to production, exclude devices,
   and use Play App Signing" and "Release apps to testing tracks". The first
   run after an invite can fail with 401 or 403 while the grant propagates.
4. Replace the `PLAY_SERVICE_ACCOUNT_JSON` secret with the whole file.

A leaked `play-publisher` key can then publish a build of this app (signed
with the upload key, which it doesn't hold) and nothing else. Replacing it
with Workload Identity, as below, is still the way to have no key at all.

What the script changed is the message. It now recognises that answer and
names the key id and account to look for, because "Invalid JWT Signature" on
its own reads like a bug in the code that signed it, which is where this
investigation started. The key id is not a secret: it is the name the console
shows for the key. The self-test's "key Google doesn't know" case now gets
Google's exact wording from the fake and checks the message names the key.

The general lesson: a credential has a lifetime of its own, managed somewhere
the repository can't see. When the first real run fails at sign-in, check
the credential before the code, and make the error point at the credential.

### Workload Identity, not done

The service-account JSON is still a long-lived key in a GitHub secret.
`deploy.yml` can sign in to Google without one (Workload Identity Federation,
`docs/security-medium-findings.md` §6): GitHub mints a short-lived token that
says "this is a run of this repository", and Google exchanges it for
credentials of a service account. The same would work here, and needs things
only the owner can make:

1. a workload identity pool and GitHub provider in the Google Cloud project
   linked to Play (the deploy's can be reused if it is the same project),
   restricted to this repository;
2. `roles/iam.workloadIdentityUser` on the Play service account for that
   provider's principal;
3. `id-token: write` on the release job, and in `play-publish.sh` two calls
   in place of the signed claim: GitHub's OIDC token to Google's STS
   endpoint, then `generateAccessToken` on the service account.

Then `PLAY_SERVICE_ACCOUNT_JSON` can be deleted along with the key. It wasn't
done here because it can't be tested without the provider, and a release
workflow that fails until someone finishes a console setup is worse than a
key in a secret.

### The shape of the mistake

Pinning answers "can this code change under me?". It doesn't answer "should
this code hold this credential?". The second question has a short answer for
the few secrets that can't be taken back, and a release key is one: the code
that touches it should be short enough to read and live where it is reviewed.

## Flutter is pinned

The release of 16 November 2026 failed in `bundleRelease`, two minutes into
Gradle, before any of our code compiled:

```
Your project's Gradle version (8.14.5) is lower than Flutter's minimum
supported version of 9.3.1.
```

Nothing in the repository had changed. Flutter 3.50.0 had become stable on
11 November, and the workflow installed whatever stable was current.

### What moved

The Flutter Gradle plugin checks three versions on every build and fails
below a floor (`DependencyVersionChecker.kt` in `flutter_tools`). Between
3.47.9 and 3.50.0 every floor jumped a major line:

|        | ours   | 3.47.9 fails below | 3.50.0 fails below |
|--------|--------|--------------------|--------------------|
| Gradle | 8.14.5 | 8.14.0             | 9.3.1              |
| AGP    | 8.13.0 | 8.11.1             | 9.1.1              |
| Kotlin | 2.3.21 | 2.2.20             | 2.4.10             |

The log names only Gradle because the checks run one after another and the
first one throws. Raising the wrapper alone would have spent another release
run to learn about AGP, and a third to learn about Kotlin.

AGP 9 is not a version bump. `android/settings.gradle.kts` explains why it was
deferred when the 1.0.2+11 build hit the previous floors: AGP 9 turns on
`android.newDsl` and `android.builtInKotlin`, the second replacing the
`kotlin-android` plugin `app/build.gradle.kts` applies, and every third-party
plugin in `pubspec.yaml` builds its Android half under the same AGP. That is a
migration to make on a branch and prove with a full build, not something to
find out about in the release job, which is the only place this repository
builds Android.

### The fix

`install-flutter.sh` takes the version as its second argument and installs
exactly that stable release, still checked against the SHA-256 Flutter's list
names for it. The workflow passes `3.47.9`, the last stable before 3.50 and the
release whose floors the versions in `settings.gradle.kts` were chosen
against. A version the list doesn't have fails the step with
`Flutter's release list has no stable <version>`, before anything downloads.

Only the release job is pinned. `web.yml` still takes the current stable from
`subosito/flutter-action`; the web build has no Gradle and none of these
floors. The two can now differ by a Flutter release, which matters only if
the app starts depending on something new in the SDK — `flutter test` in the
release job runs on 3.47.9 and would show it.

### Moving the pin

Move it as part of the AGP 9 migration, in the same change: Gradle, AGP and
Kotlin to the new Flutter's floors (its `DependencyVersionChecker.kt`, and its
app template's versions in `gradle_utils.dart`), `kotlin-android` removed, the
three version comments in `settings.gradle.kts` and this workflow line
updated, then a manual run of the workflow before the next tag. Moving it
without the migration repeats this failure; doing the migration without moving
it changes nothing the release builds.

### The shape of the mistake

An unpinned toolchain is a dependency that updates itself on a schedule
nobody here controls, and a release is the first thing to run it. The
settings comment had already recorded one floor raised under us; the answer
then was to meet the floor, which kept the workflow open to the next one. A
pin turns "Flutter released" into a change someone makes on purpose, with a
build to prove it.

## Not covered

- **iOS / App Store.** This workflow is Android only. iOS needs a macOS
  runner, an Apple Developer account, certificates and provisioning profiles,
  and upload via `altool`/Fastlane — a separate piece of work.
- **Release notes beyond English and German.** Only `en-US` and `de-DE` are
  generated; other locales fall back to the default language.
