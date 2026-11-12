# The Low findings in the infrastructure: files nothing reads back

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
