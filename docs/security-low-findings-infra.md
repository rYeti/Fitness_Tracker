# The Low findings in the infrastructure: files nothing reads back

> **Note (2026-11-16):** `InfrastructureFilesTests` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

The infrastructure half of the Low and Info findings of the November 2026
security review (issues rYeti/Fitness_Tracker#189, #190 and #201). The Medium
findings are in `docs/security-medium-findings.md`.

These findings share one property. A Dockerfile, a workflow, an nginx config
and a `.dockerignore` are all read by exactly one program, once, far from
where the code is written, and that program reports nothing when the file is
merely unwise. The compiler never opens them. The test suite never opens them.
Each section says what was wrong, why nothing reported it, and what now would.

Line references are to the commit that introduced each section.

| § | Finding | What it was | Fixed by |
|---|---|---|---|
| 1 | FF-SEC-021 | the API ran as root; the image build took the whole folder | `USER $APP_UID`, a `.dockerignore` |
| 2 | FF-SEC-026 | the website image served its Dockerfile and tools | already fixed; now pinned by a test |
| 3 | FF-SEC-016 | nothing compared the packages with the advisory database | a last step in `api.yml` and `web.yml`, Dependabot security updates |
| 4 | FF-SEC-025 | the committed Firebase key may be unrestricted | a checklist for the owner (not verifiable from the repo) |
| 5 | #201 | the Play key and the keystore shared a job with community actions | our own upload and install scripts |
| 6 | FF-SEC-015 | the console's CSP allowed inline scripts and named nothing else | hashes instead of `'unsafe-inline'`, a full policy in nginx |

---

## 1. Root by default (FF-SEC-021)

`FitTracker.Api/Dockerfile` had no `USER` line, so the API ran as root inside
its container. Nothing about the API needs root: it listens on 8080 (ports
below 1024 are the only ones root is needed for), it writes no file under
`/app`, and its one disk path, the local attachment store, is for development
and lives under the temp directory. Root was simply what Docker gives a
process that doesn't ask for anything else.

What root buys an attacker is the step after the first bug. A flaw that lets
someone run code in the process is bad under any user. As root, that code can
also rewrite the application's own DLLs, and every request served by that
instance afterwards runs the attacker's build. As uid 1654 it can't: `/app` is
owned by root and the process may only read it.

The fix is one line, `USER $APP_UID`, after the files are copied. Microsoft's
.NET images have shipped a ready-made unprivileged user called `app` since
.NET 8 and export its id as `APP_UID`, so there is no `adduser`, no `chown`
and nothing to keep in step with the base image. The line sits *after*
`COPY --from=build` on purpose: files copied while the user is still root are
owned by root, which is what makes them read-only to the app.

The second half of the finding is the build. `COPY . .` copies the *build
context*, which is the whole `FitTracker.Api` folder as it is on the machine
running `docker build`. In CI that folder is a fresh checkout. On a
developer's machine it also holds `bin/`, `obj/` and whatever
`appsettings.Development.json` they keep, with its local connection string
and keys, and `.gitignore` means nothing to Docker. `dotnet publish` would
then copy that settings file into the image. `FitTracker.Api/.dockerignore`
now leaves out `bin/`, `obj/`, every `appsettings.<something>.json`, `*.user`
and `.vs/`. The base `appsettings.json` has only one dot, so the pattern
doesn't touch it, and the app needs it.

**How it was checked.** The image was built from this Dockerfile with a stray
`appsettings.Development.json` placed in the folder first:

```
$ docker run --rm --entrypoint id ff-api
uid=1654(app) gid=1654(app) groups=1654(app)
$ docker run --rm --entrypoint sh ff-api -c 'ls /app | grep appsettings; touch /app/x'
appsettings.json
touch: cannot touch '/app/x': Permission denied
```

The home directory (`/home/app`) is writable, which is where ASP.NET keeps its
data-protection keys. Not checked: a start on Cloud Run itself. Cloud Run runs
containers as whatever user the image names, and the first deploy after this
change is the place to watch for a start-up failure.

**Why nothing said anything.** A container that runs as root passes every
test, because tests don't run in the container, and root is never refused
anything. The only symptom of too much privilege is an incident.
`InfrastructureFilesTests` now reads the Dockerfile and fails if the last
`USER` of the runtime stage isn't `$APP_UID`, and reads the `.dockerignore`.
That is a test of the text, not of the image; it exists so the line isn't
removed by someone tidying up.

> **A default nobody chose is still a decision, and it was made by whoever
> wanted the tool to work for everyone.**

---

## 2. A web root is a publication (FF-SEC-026)

The finding was that `website/Dockerfile` copies the whole `website/` folder
into nginx's web root, so `forgeform.de/Dockerfile` and everything under
`tools/` were served. By the time this was picked up it had been fixed:
`website/.dockerignore` (commit `8a3d75f`) leaves out `tools/`, `Dockerfile`
and itself, and the Dockerfile moves `nginx.conf` out of the web root. An
image built from the current folder holds only the pages and their assets:

```
$ docker run --rm ff-website ls -a /usr/share/nginx/html
50x.html  app.html  assets  cancel.html  de  favicon.png
impressum.html  index.html  privacy.html  terms.html
```

Nothing was changed except a test (`InfrastructureFilesTests`) that fails if
one of those three lines leaves the `.dockerignore`.

The shape is still worth naming, because the fix is a deny-list and a
deny-list has the finding's own weakness: a new file in `website/` is public
unless someone remembers to exclude it. The console's image does it the other
way round (`fittnes_tracker/.dockerignore` excludes `*` and re-admits two
paths). The website wasn't changed to match, because its content *is* the
folder: every new page would need a line, and a forgotten line is a page that
404s in production while working locally. The rule that follows instead:
**nothing that isn't meant to be public goes in `website/`**, with `tools/`
the one exception the ignore file names.

> **Copying a folder into a web root publishes the folder, including
> whatever is added to it next year.**

---

## 3. A package is correct until the day it isn't (FF-SEC-016)

The API has about ten direct NuGet packages and several times that
transitively; the app has dozens of pub packages; the E2E suite has an npm
tree. Nothing compared any of them with the public advisory database. The
only mention of `dotnet list package --vulnerable` was a sentence in
`docs/security-rate-limits-and-dotnet10.md` telling a person to run it after a
framework upgrade.

**Why nothing said anything.** A vulnerable package compiles, passes its tests
and serves requests exactly as it did the day before the advisory. The
vulnerability isn't a change in the repository at all: it is a change in what
the world knows about a file that didn't change. No check that runs on the
code can see it. Only a check that asks someone else's database can.

### 3a. What runs now

| Ecosystem | Where | Command | Fails on |
|---|---|---|---|
| NuGet | `api.yml`, last step | `dotnet list FitTracker.sln package --vulnerable --include-transitive --format json`, read with `jq` | High or Critical |
| pub | `web.yml`, last step | `dart pub outdated --json`, `isCurrentAffectedByAdvisory` | any advisory (pub reports no severity) |
| npm | `web.yml`, last step | `npm audit --audit-level=high` in `e2e/` | High or Critical |

All three are extra steps in jobs that already had the SDK installed and the
packages restored, so they cost a few seconds each and no new workflow, which
matters in a private repository with a minutes budget. `dotnet list` exits 0
whatever it finds, which is why its JSON is read rather than its exit code.

Both filters were tried against a real advisory before they were trusted: a
throwaway project pinning `Newtonsoft.Json 12.0.1` produced
`Newtonsoft.Json 12.0.1: https://github.com/advisories/GHSA-5crp-9r3c-p9vr`,
and one pinning `http 0.13.0` produced `http 0.13.0`. On the day of the change
all three ecosystems were clean.

### 3b. Why the step is last

An advisory arrives on its own schedule. If the audit ran first, the day a
MimeKit advisory is published every pull request would go red before its
tests ran, and in `web.yml` a push to `main` would stop before the deploy,
including the push that fixes something else urgently. So the step is the
last one in each job: tests have reported, the console has deployed, and then
the run turns red. A red run with a one-line reason is the notification.
(`deploy.yml` has no audit at all, for the same reason: the API's deploy must
never wait on a database of other people's bugs.)

### 3c. Dependabot, and the two switches only the owner has

`.github/dependabot.yml` already listed `github-actions`. It now lists
`nuget`, `pub` and `npm` too, each with `open-pull-requests-limit: 0`. That
number is deliberate. With a limit above zero Dependabot opens a pull request
for every new version of every package, weekly, and each one runs `web.yml`:
a Flutter build and the whole E2E suite. A limit of zero switches those
version-bump PRs off and keeps the entry for *security updates*, which are
PRs Dependabot opens only when an advisory names a version in a lockfile.

The CI steps only run when someone pushes. A quiet month would notice
nothing. What covers that is GitHub's own alerting, which can't be turned on
from a file. **The owner needs to do this once**, in the repository's
Settings → Advanced Security (formerly "Code security and analysis"):

1. enable **Dependency graph** (private repositories have it off by default);
2. enable **Dependabot alerts**;
3. enable **Dependabot security updates**.

After that, the Security tab lists alerts and an advisory against a locked
package produces an email and a PR without anyone pushing.

Not done: `docker` in Dependabot. The Dockerfiles name floating tags
(`nginx:alpine`, `aspnet:10.0`), which are rebuilt upstream and picked up on
every image build; Dependabot only has something to propose for a pinned
version or digest. Also not done: a scheduled workflow. It would duplicate
what the alerts do for free.

> **"Up to date" is a fact about the day you checked. Anything true only as
> of a date needs something that checks again.**

---

## 4. A key that is meant to be public, and how public (FF-SEC-025)

`fittnes_tracker/android/app/google-services.json` is committed and contains
an `AIza…` API key for the Firebase project `fittnes-tracker-40c81`. That is
normal: the file ships inside every APK, so the key is public the moment the
app is on Play, and it identifies the project rather than authorising
anything. What it must not be is *unrestricted*. An unrestricted key lets
anyone call any Google API that happens to be enabled on the project, on the
project's quota and, for paid APIs, its bill.

Whether it is restricted is a setting in Google Cloud. Nothing in the
repository records it and nothing here can read it, so this section is a
checklist, not a fix.

**In the Google Cloud console**, project `fittnes-tracker-40c81` → *APIs &
Services* → *Credentials* → *API keys*. Open the key whose value starts
`AIzaSyCz` (Firebase names it "Android key (auto created by Firebase)").

1. **Application restrictions** must be **Android apps**, with one entry per
   signing certificate, each for package `com.forgeform.app`:
   - the **Play app signing** certificate's SHA-1 (Play Console → the app →
     *Test and release* → *App integrity* → *App signing*). This is the one
     installed builds carry, so without it push stops working for users;
   - the **upload key**'s SHA-1 (same page), for bundles installed directly;
   - a debug keystore's SHA-1 only if a debug build needs push
     (`keytool -list -v -keystore ~/.android/debug.keystore -storepass android`).
2. **API restrictions** must be **Restrict key**, with only what the app's one
   Firebase product (Cloud Messaging) uses on the device:
   - *Firebase Installations API*;
   - *FCM Registration API*.

   The server sends pushes with a service account, not this key, so *Firebase
   Cloud Messaging API* doesn't need to be on the list.
3. On the same page, check there is **no second, unrestricted key** left over
   (a "Browser key" or "Server key" Firebase created). Delete any that
   nothing uses.

**Verifying.** From any machine, with the full key from the JSON file:

```
curl -s -o /dev/null -w '%{http_code}\n' -X POST \
  "https://firebaseinstallations.googleapis.com/v1/projects/fittnes-tracker-40c81/installations" \
  -H "x-goog-api-key: <the key>" -H "Content-Type: application/json" -d '{}'
```

A restricted key answers `403` (the request carries no Android package and
certificate). A `400` means the key was accepted and only the body was
refused: it is unrestricted. Then install the Play build on a phone, sign in
and send a chat message from another account: a push arriving proves the
restriction didn't lock the real app out. A restriction can take a few
minutes to apply.

The RevenueCat `goog_…` key in `access_provider.dart` is a public SDK key by
design and needs nothing.

**Why nothing said anything.** The repository holds the key and not the
policy attached to it. A finding that can only be settled in somebody's
console can't be closed by a commit, and saying so is the honest result.

> **A secret scanner can tell you a key is in the repo. Only the provider can
> tell you what the key is allowed to do.**

---

## 5. The release key met code nobody here had read (#201)

The Android release job decodes the upload keystore and holds the Play
service account. It also ran two community actions: one uploaded the bundle,
one installed Flutter. Both were pinned to a commit, which stops them
changing, and neither had been read. The job now runs only GitHub's own
`actions/*`. The upload is `.github/scripts/play-publish.sh` (bash, curl,
openssl, jq) and Flutter comes from `.github/scripts/install-flutter.sh`.

The full account is in `docs/android-release.md`, "The upload is our own
script": what was carried over from the old step, why the commit is still
sent exactly once, how a refused commit is now told apart from a lost answer,
the local fake of Google's endpoints the script is tested against on every
push, and what remains unverified (a real publish) and undone (Workload
Identity). Two tests in `InfrastructureFilesTests` hold the result: every
`uses:` in every workflow names a 40-character commit, and the release
workflow's name only `actions/`.

One thing was noticed and left: `web.yml` still installs Flutter with
`subosito/flutter-action` in a job that can push the console image and holds
the Dokploy key, and writes `${{ secrets.GITHUB_TOKEN }}` straight into a
script. Neither is a release key, and the first is cached there for a reason
(it runs on every push). They are named here so the next review doesn't have
to find them again.

> **Pinning answers "can this code change under me?". It doesn't answer
> "should this code hold this credential?".**

---

## 6. A policy that only did one job (FF-SEC-015)

The console's Content-Security-Policy was written for one purpose, and did it:
keep `purchases_flutter`'s import from `cdn.jsdelivr.net` from leaving the
browser (`docs/legal-compliance-eu-de.md` §17.1). It read
`script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval' blob:` and nothing else,
plus `frame-ancestors 'none'` from nginx. That meant any script injected into
the page would run, since `'unsafe-inline'` allows it, and could then send
whatever it found to any host, because nothing restricted `connect-src`. In a
browser the refresh token and the chat key are in the page's reach (§7 of the
Medium findings), so "a script in the page" is the expensive bug.

### 6a. Two places, and why both

A browser enforces every policy it is given, and a request has to pass all of
them. The console has two:

| Where | What it says | Why there |
|---|---|---|
| `web/index.html`, `<meta>` | `script-src`, `worker-src`, `object-src 'none'`, `base-uri 'self'` | travels with the bundle, so the jsDelivr refusal holds on any host, `serve-web.mjs` and the E2E suite included |
| `nginx.conf`, header | the whole policy: `default-src 'self'` and every host the deployment talks to, `form-action`, `frame-ancestors` | the hosts are a deployment's facts, and `frame-ancestors` only works as a header |

The meta tag can't name the API: `FORGE_API_URL` is a build define, and a local
review build points at `127.0.0.1:5080`. If the meta tag said
`default-src 'self'`, every one of those builds would refuse its own API. So
the meta tag holds only what is true of every build, and nginx, which serves
exactly one deployment, names that deployment's hosts:

| Directive | Allows | For |
|---|---|---|
| `connect-src` | the API over `https:` and `wss:` | REST and the SignalR socket |
| | `https://*.r2.cloudflarestorage.com` | presigned uploads and downloads (chat attachments, progress photos, demo videos); `*.` matches the `eu.` jurisdiction host too |
| | `world.` and `search.openfoodfacts.org` | food search and barcode lookup |
| `img-src`, `media-src` | `'self' data: blob:` and R2 | a photo or video `Image.network`/`<video>` loads by URL, and decrypted attachments shown from `blob:` URLs |
| `worker-src` | `'self' blob:` | media_kit's hls.js starts its worker from a blob |
| `font-src` | `'self' data:` | the bundled fonts and `web/fallback-fonts/` |
| `style-src` | `'self' 'unsafe-inline'` | the engine writes inline styles on every element it creates; a style can't run code |

The header's `script-src` is the meta tag's, word for word. It has to be: a
source in one and not the other is refused.

Two hosts are not in the list and would need adding: `FORGE_MEDIA_URL`, the
built-in exercise pictures' bucket (`docs/built-in-exercise-images.md`). It is
empty in production today, so no pictures are fetched, and the build that sets
it must add its origin to `img-src` and `connect-src`. The other is a
different API host, which replaces the one named. Stripe needs nothing,
because checkout is a navigation to Stripe's page, not a frame or a request
from this one.

`Permissions-Policy: camera=(self), microphone=(self), geolocation=(),
payment=(), usb=()` goes with it: the barcode scanner needs the camera and
voice notes the microphone, nothing needs the rest.

### 6b. The inline scripts, and the one nobody wrote

Replacing `'unsafe-inline'` with hashes means listing every inline script the
page runs. There are two, and only one is in `index.html`.

The first is the splash screen's `removeSplashFromWeb()`, written into
`index.html` by `flutter_native_splash`. It is allowed by its SHA-256.

The second came out of the first attempt. With only the splash hash, the app
stopped booting with `TypeError: a[b] is not a function`. A probe that logged
every `<script>` added to the page found it: `purchases_flutter` doesn't
import its CDN script directly. It inserts an **inline** script that defines
`window.after_rc_load_callback`, and that function does the `import()`. Under
`'unsafe-inline'` the inline script ran and the CSP refused only the
`import()`. That refusal is what §17.1 relies on, and the plugin's promise then
simply never completes. With the inline script blocked, the callback never
existed, and the plugin's registration called `undefined` before the app's
`main` ran. So the second hash (`sha256-NwUp…`) is the plugin's own text, for
`purchases_flutter`'s web code at the version in `pubspec.lock`. The import
inside it is still refused, as before.

That hash is the fragile part. A `purchases_flutter` upgrade that changes one
character of that script breaks every page load of the web app. Two things
catch it, both already in CI: `app-boot.spec.ts` fails to boot, and its new
test fails on any CSP violation but the jsDelivr one, naming the directive.
The browser's console names the hash it wanted, so the fix is to copy it into
both places. The splash hash is checked without a browser:
`InfrastructureFilesTests` hashes every inline script in `index.html` and
fails unless the meta tag and the header both list it, and fails if
`'unsafe-inline'` comes back.

### 6c. What was checked, and what wasn't

The bundle was built with `web.yml`'s flags and served by an image built from
`fittnes_tracker/Dockerfile`, so with the real `nginx.conf` and both policies.
Against it:

- `app-boot.spec.ts` (three widths): 24 pass, including the two new tests: no
  violation during boot but jsDelivr's, and an injected inline script and a
  foreign script both refused. The three failures are "still 404s a missing
  asset", an older difference: nginx's `try_files … /index.html` answers a
  missing `.png` with the app shell, which `serve-web.mjs` doesn't. It is
  unrelated to the policy and was left for its own change.
- In the booted page, a probe made the requests a signed-in session makes,
  and recorded every `securitypolicyviolation`: a websocket to the API's
  `wss:` origin, `fetch` to the API, a `PUT` and an image and a video from an
  R2 host, Open Food Facts, a blob worker, `zxing/` loaded as the scanner
  loads it (`window.ZXing` defined), a fallback-font fetch and sqlite's wasm.
  None was refused. A `POST` and an image to an unknown host were.

Against `serve-web.mjs` (meta policy only, which is what CI runs):
`app-boot`, `test-phone-findings` and `text-wrap` all pass (27 passed, the
signed-in ones skipped).

**Not exercised: a signed-in session.** No seeded local API was run, so no
real chat over SignalR, no real attachment, photo or video from R2, no
camera, no Open Food Facts answer. The probe above shows the policy *allows*
each of those requests. It can't show that the app makes no request of a
kind the probe didn't think of. That is why the policy keeps
`style-src 'unsafe-inline'` and `data:`/`blob:` for images, media and fonts.
The first release after this is worth a minute with the browser console open
on the chat and a client's photos. A violation is logged there by name.

**Why nothing said anything.** A permissive policy and a missing policy both
pass every test, because a test only notices a policy when it *refuses*
something. The original policy was checked for exactly the one refusal it was
written for. A rule that is only ever tested for what it blocks drifts toward
blocking only that.

> **A security header is tested twice: once that it refuses the bad thing,
> and once that it refuses nothing the app needs. The second is the one that
> breaks production, so it is the one that needs a browser.**

## 7. What the review found, and the test that was missing

The independent review of this work found one defect that would have reached
production and three smaller ones.

**`connect-src` refused a picked file.** On the web, `image_picker_for_web`
hands back an `XFile` that holds only an object URL (`blob:…`), and
`XFile.readAsBytes()` reads it back with an `XMLHttpRequest`. That request is a
connection, so `connect-src` governs it, and `'self'` never matches a `blob:`
URL. With the header as first written, adding a progress photo or sending a
chat photo or video would have failed in every browser — trainers on the
console and iPhone owners on the web app — and only there. The header now lists
`blob:` in `connect-src`.

Why nothing caught it says more than the defect. §6c's probe tried the hosts it
could think of, and the E2E suite never saw the header at all:
`e2e/tools/serve-web.mjs` sent only the meta tag's policy, and the meta tag
deliberately leaves the hosts out. Every `connect-src`, `img-src` or
`media-src` regression could therefore only ever show up in production. The
static server now reads the `Content-Security-Policy` and `Permissions-Policy`
headers out of `fittnes_tracker/nginx.conf` and sends them, so the suite runs
under exactly the policy nginx sends (a run against a local API names it in
`E2E_API_ORIGIN`, which takes the production API's place). `app-boot.spec.ts`
gained a test that reads a `blob:` URL back with XHR, the way the picker does;
it fails without `blob:` and passes with it.

**The release job.** A 408 or 429 answering the commit can come from a gateway
in front of Play and says no more than a 502 does, so `play-publish.sh` now
reports those as "may or may not have shipped" too (`play-publish.test.sh` has a
408 case). And the build step leaves the Gradle and Kotlin daemons running as
the same user, with third-party Gradle plugins loaded; a same-user process can
read another's environment and argv, which is where the service account and its
token are about to be. A **Stop build daemons** step now ends them before the
publish step. This was no better under the community action; it is simply the
next weakest point once that action is gone.

**Left as it is:** `install-flutter.sh` takes the current stable release and
checks its SHA-256 from the same origin, which catches a corrupt download, not a
tampered one, and can build a release with a Flutter version web CI never
tested — the same as `subosito/flutter-action` with `channel: stable` did.
Pinning a version for both workflows together is a separate decision.

> **A policy the tests never load is not tested, however many tests mention it.**
