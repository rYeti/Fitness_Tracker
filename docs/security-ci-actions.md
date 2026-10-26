# Who runs inside the release job

`android-release.yml` is the one workflow in this repository that holds the
keys to the app itself. Its single job decodes the **upload keystore** and
writes its passwords to `android/key.properties`, reads the **Play service
account** that can publish to every track including production, and runs with
`contents: write` so it can push the `play/<version>` tag and the release
stamp. Anyone whose code runs in that job can sign an APK that Play accepts as
ForgeForm, or push one straight to testers, or rewrite `main`.

The audit question was simple: whose code runs there? Until this change the
answer included "whoever controls two tags on two other people's
repositories", and every step after the build could read all three secrets
off the disk. This document explains what that meant, what changed, and the
rule to keep.

## What was wrong

### A tag is a pointer anyone with write access can move

The job used two third-party actions:

```yaml
- uses: subosito/flutter-action@v2
- uses: r0adkll/upload-google-play@v1
```

`@v2` is not a version. It is a git tag, and a git tag is a mutable pointer:
the action's maintainer — or anyone who takes over their account, or a
compromised CI token on their repository — can point `v2` at a new commit
tomorrow, and the next release run executes it with no change in this repo and
no review. This is not hypothetical; it is exactly how the `tj-actions/changed-files`
compromise in March 2025 reached thousands of workflows: the attacker
re-pointed existing version tags at a commit that dumped the runner's memory,
secrets included, into the build log.

`r0adkll/upload-google-play` is handed `serviceAccountJsonPlainText` directly,
so the Play credential is its input by design. `subosito/flutter-action` gets
no secret as an input, but it runs in the same job, on the same disk, with the
same token, before the keystore is restored and while the job's environment
can still reach everything later steps will create.

### Everything stayed on disk for everything that came after

Three secrets were left lying around longer than anything needed them:

| What | Where | Needed until | Removed |
|---|---|---|---|
| Upload keystore | `$RUNNER_TEMP/upload-keystore.jks` | end of `flutter build appbundle` | after **Record the release** |
| Keystore passwords | `fittnes_tracker/android/key.properties` | end of `flutter build appbundle` | after **Record the release** |
| `GITHUB_TOKEN` (contents: write) | `.git/config`, `http.https://github.com/.extraheader` | the two pushes in **Record the release** | never (job end) |

The publish action ran *between* the build and the cleanup, so it found the
keystore and its passwords sitting in known paths even though uploading an
already-signed bundle needs neither. And `actions/checkout` by default writes
the job token into the repository's git config so later `git push` calls just
work — which also means every later step, every pub package's build hook and
every Gradle plugin the build resolves, can read a token that can push to this
repository.

### Why nothing reported it

There is nothing for a compiler or a test to fail on. `@v2` and a 40-character
SHA are both valid YAML and both resolve; the workflow ran green before and
would run green after a tag was re-pointed at malicious code — a well-built
attack is designed to keep it green. The keystore cleanup *was* there, marked
`if: always()`, which reads as "handled"; only its position in the step list
says when it runs, and no check reads position. `persist-credentials` is a
default nobody sees unless they go looking for it. All three are properties of
*who else* runs in the job, and the job's own success says nothing about that.

## What changed

**The two third-party actions are pinned to commits.**

```yaml
- uses: subosito/flutter-action@1a449444c387b1966244ae4d4f8c696479add0b2 # v2.23.0
uses: r0adkll/upload-google-play@e738b9dd8f2476ea806d921b64aacd24f34515a5 # v1.1.5
```

The SHAs are what `v2` and `v1` pointed at when this was written (resolved with
`git ls-remote --tags`; `v2` and `v2.23.0` are the same commit, as are `v1` and
`v1.1.5`), so the run executes the same code it did yesterday. A commit SHA
cannot be moved: changing what runs now takes a commit in this repository. The
trailing `# vX.Y.Z` comment is for humans and for Dependabot, which reads it to
propose updates as ordinary, reviewable diffs.

**The keystore is removed straight after the build.** The `Remove signing
material` step moved from after `Record the release` to directly after
`Build app bundle`, still `if: always()`, so a failed or timed-out build
cleans up too. The publish step now runs with neither the keystore nor
`key.properties` on disk. The Play service account is still passed to the
publish action, because uploading is that action's job — which is exactly why
it is pinned.

**The push token is only configured in the step that pushes.** Checkout now
runs with `persist-credentials: false`. It still uses the token to fetch (that
is how `fetch-depth: 0` brings the `play/*` tags the build number is computed
from); it just doesn't leave it behind. `Record the release` gets the token as
`GH_TOKEN`, writes the same `extraheader` checkout would have written, masks
it, and removes it in an `EXIT` trap, so the header is gone however the step
ends — including each of its `exit 1` paths. The tag push, the stamp commit,
the fetch-and-rebase retry loop and every message they print are unchanged.

Nothing about versioning or release notes moved: the preflight, the build
number, the `## Unreleased` stamping and the summary read exactly what they
read before. See `docs/android-release.md` for those rules.

## What this does not close

A pinned action still runs with this job's permissions, and an action can ask
for `${{ github.token }}` as a default input value without the workflow passing
it — so `persist-credentials: false` keeps the token off the disk, not out of
reach of an action that wants it. Pinning is what makes that acceptable: the
code that would have to ask is the code reviewed when the SHA was chosen.

Splitting the job — build in one job with `contents: read`, record in a second
with `contents: write` — would take the write token out of the build entirely.
It was rejected for now because the Record step's failure messages and the
Summary both depend on running in the same job as the publish (a publish that
succeeds followed by a recording job that never starts is the "burned
versionCode, no tag" failure `docs/android-release.md` spends a chapter on), and
moving that boundary is a release-process change, not a hardening one.

GitHub's own actions (`actions/checkout`, `actions/setup-java`,
`actions/upload-artifact`) are still referenced by major tag. They are
maintained by the platform that already holds every secret in the run, so a
compromise of their tags is a compromise of GitHub itself. `web.yml` still uses
`subosito/flutter-action@v2`, and `deploy.yml` uses
`google-github-actions/auth@v2` with the GCP service-account key; the second is
the same shape of risk as the one fixed here and is the obvious next pin.

## The rule

**In a job that holds a signing key or a store credential, a third-party
action is pinned to a full commit SHA with its version in a comment, and a
secret exists on disk only for the steps that use it.** To update an action,
look up the release's commit (`git ls-remote --tags https://github.com/<owner>/<repo>`,
taking the `^{}` line for an annotated tag), read the diff since the pinned
commit, and change the SHA and the comment together.

The shape of the mistake is general: a reference that reads like a version
but is really a pointer someone else controls, and a cleanup step whose
existence was checked but whose position was not. Both look finished in the
diff; only asking "who runs between this secret appearing and it being
removed?" shows that they aren't.
