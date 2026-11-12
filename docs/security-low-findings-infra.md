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
