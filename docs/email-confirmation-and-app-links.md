# Confirming the email address, and reset links Android checks itself

Two issues from the follow-up to the November 2026 security review, both about
the same credential: the email address. Password resets are mailed to it, so
it is the key to the account (`docs/security-medium-findings.md` §3). Issue
#200 asks whether the address a user typed at registration reaches them at
all. Issue #199 asks whether the reset link mailed to it reaches *ForgeForm*
on an Android phone, or could reach another app.

| § | Issue | What was missing | What was built |
|---|---|---|---|
| 1 | #200 | nothing ever checked a registered address | a link, a page with a button, a banner with a resend, a flag the server owns |
| 2 | #199 | the reset link reached the app only through browsers honouring `intent:` | a verified Android App Link, served `assetlinks.json`, a configuration switch |

Line references are to the commits that introduce this document.

---

## 1. An address nobody checked (issue #200)

### 1a. What was wrong

`RegisterAsync` stored whatever address was typed. A typo (`anna@gmial.com`)
gave the account a recovery address belonging to nobody, or to a stranger,
and nothing said so until the day the user needed a reset. The same gap made
registration answer "that address is taken" while forgot-password was careful
to say nothing: the low-findings document (§1, "Not done") put the fix for that
behind this one.

No test could have failed. Every registration test sends a well-formed address
and gets an account; whether a mailbox exists is not something a type or an
in-memory database can know. The gap was in what the code never asked.

### 1b. The rule, and where it lives

The owner chose the **gentle** rule:

- an unconfirmed account signs in and uses the app as before;
- the app shows "Confirm your email address" with a **Resend** action;
- a password reset is still sent to an unconfirmed address (refusing it would
  lock out exactly the user who registered, never confirmed, and forgot their
  password);
- every account that existed before this change counts as confirmed.

"Gentle" refuses nothing, so what does it mean for the API to *enforce* it?
That the flag is the server's and only proof sets it. `User.EmailConfirmedAt`
is written in three places and no others:

| Writer | Proof |
|---|---|
| `AuthService.ConfirmEmailAsync`, from `POST api/Auth/verify-email` | a token that was mailed to the address |
| `AuthService.ConfirmEmailChangeAsync` | the new mailbox clicked its own email-change link |
| migration `20261112210039_EmailConfirmation` | the account predates the check |

No endpoint takes a "confirmed" claim from the app, and the app decides
nothing: it shows a banner when the status answer says `emailUnconfirmed`.
Whether a later, stricter rule refuses something (a trainer invite, say) is a
one-line check on that column, made on the server.

### 1c. The flow

```
register ──▶ Users row (EmailConfirmedAt null) + EmailConfirmationTokens row
             (SHA-256 of a 32-byte token, 7 days) ──▶ mail: …/api/Auth/verify-email?token=…
mailbox ── GET  verify-email?token= ──▶ a page with one button (changes nothing)
        ── POST verify-email (form)  ──▶ EmailConfirmedAt = now, token used
app ── GET api/TrainerClient/status ──▶ { …, emailUnconfirmed: true }  ──▶ banner
    ── POST api/Auth/email-confirmation ──▶ 202 sent · 204 already confirmed
                                            429 too_many_requests · 503 email_not_sent
```

It copies the email-change flow (`ConfirmEmailChangeAsync`) on purpose,
because that flow already answered the hard questions:

- **The token is stored hashed** (`HashToken`), like reset and refresh
  tokens: a read-only leak of the table confirms nobody.
  `The_stored_hash_is_not_a_token` presents the stored value and is refused.
- **GET shows a page; only its POST applies.** Mail providers open links to
  scan them. A registration with a mistyped address mails a stranger, and if a
  GET confirmed, the stranger's scanner would confirm the typo for them, which
  is exactly the case the check exists to catch. The page is the email-change
  page's: the same `Page` helper (`no-store`, `noindex`, the API's
  `frame-ancestors 'none'` from `SecurityHeaders`), a relative
  `action="verify-email"` so the form posts only to the API that served it,
  and no script.
- **The page is worded in the reader's language** from `Accept-Language`, and
  the mail carries both languages, like the email-change mails, because the
  API knows no user's locale.

Three decisions differ from email change, and each has a reason.

**The token is in the query, not the fragment.** The reset link moved its
token into the fragment so no request log keeps it (FF-SEC-003). A reset
token is an account; a confirmation token proves a mailbox and grants
nothing, and the page needs it server-side to write it into the form without
a script. The email-change link made the same choice.

**Several links can be live at once.** A resend does not cancel the earlier
link: someone who taps Resend and then finds the first mail should not be told
it expired. Any live link confirms; confirming twice keeps the first time
(`EmailConfirmedAt ??= now`).

**The resend budget is counted from the table.** At most
`ConfirmationLinksPerDay` (5) links per user per 24 hours, the registration's
included. The repo's other budgets (`LoginAttemptLimiter`,
`CancellationConfirmationLimiter`) are in-memory and per instance; Cloud Run
runs several instances and restarts them, so an in-memory budget for "mails
to one address" would be several budgets, each forgotten on a restart. The
rows already exist, so counting them (`IX_EmailConfirmationTokens_UserId_CreatedAt`)
is a durable budget for nothing. It only holds if rows outlive the window, so
`ConfirmationLinkLifetime` (7 days) is at least the window, and the sweeper,
which deletes *expired* rows only, never shortens it. A link whose mail failed
is deleted at once, so a mail outage doesn't spend the budget.

Why a budget at all, when the caller is signed in and the address is their
own? Because the address may *not* be their own (the typo again), and an
endpoint that mails a stranger on every tap is a way to fill a stranger's
inbox from a ForgeForm account.

### 1d. Registration must not depend on the mail

`RegisterAsync` takes the link's base (`verifyBaseUrl`) from the controller,
which builds it from `App:PublicBaseUrl`, never from the Host header (the
same `PublicBaseUrl()` the reset and email-change links use). A failed send is
logged (`Could not send the address confirmation…`) and the account is made:
the user has a banner with a resend, and losing a registration to a mail
provider's bad minute would be worse than an unconfirmed address. A trainer
registration (`accountType: Trainer`) gets the same mail; the
`[Theory]` in `EmailConfirmationTests` runs both.

The parameter is optional, and null mails nothing. That is a deliberate
seam: the many tests across the suite that call `RegisterAsync` to get an
account would otherwise each receive a mail they never asked for, and one
(`EmailChangeTests`) asserts the exact list of mails sent. The cost is that a
second production caller could forget it. There is one caller,
`AuthController.Register`, and `The_register_endpoint_builds_the_link_from_configuration`
pins that it passes the configured address.

### 1e. Existing accounts

The migration adds the nullable column, then runs

```sql
UPDATE "Users" SET "EmailConfirmedAt" = CURRENT_TIMESTAMP WHERE "EmailConfirmedAt" IS NULL;
```

`CURRENT_TIMESTAMP` rather than `"Created"`: the value says when the account
was let through, and every such row sharing the migration's instant tells
grandfathered accounts apart from real confirmations, if that ever matters. It
is plain SQL both Postgres and SQLite run, so the test does not test a copy:
`The_migration_marks_every_existing_account_confirmed` reads the migration's
own `UpOperations`, runs its `SqlOperation`s against the test database, and
checks that an unconfirmed row is now confirmed and an already-confirmed one
kept its time. The migration is not a data fix that can fail on data nobody has
looked at (the trap `20261112110000_LowerCaseEmails` had to avoid): it touches
one nullable column with no index.

### 1f. In the app

The status answer the app fetches on every start
(`GET api/TrainerClient/status`) gains `emailUnconfirmed`, beside
`healthConsentRequired`, for the same reason that one is there and not on the
login response: a restored session never signs in again
(`docs/legal-compliance-eu-de.md` §17). It is named so that **absent means
false**: an older API that never sends it shows no banner, and so does a start
without a network. `AccessProvider` does not cache it.

`EmailConfirmationNotice` shows a `ConsoleBanner` (warn tone, an icon, the
words, so colour is not the only signal) at the top of the trainee dashboard
and under the trainer dashboard's licence banner, the two places each kind of
user lands. Resend is guarded before its first `await`, so a double tap sends
one mail (`docs/food-details-ui.md`); its outcome is a snackbar in the user's
language, and a 204 ("already confirmed", say on another device) takes the
banner away. The close button hides it for this visit only: it is a nudge,
and the next start asks again until the address is confirmed.

Two things in the layout were not obvious:

- **The action goes under the message.** Beside a long German sentence on a
  360 px phone the message was squeezed to a word a line, and the widget test
  (whose font draws every glyph as a square) overflowed by 463 px.
  `ConsoleBanner` gained `stackAction`, off by default so the console's
  licence banners are unchanged.
- **The notice is a plain `StatefulWidget`** that finds the auth notifier with
  `ProviderScope.containerOf` only when tapped. A `ConsumerStatefulWidget`
  would need a `ProviderScope` in every test that pumps a dashboard. The
  notice does read `AccessProvider`, which the app provides at its root but
  the console's widget tests never had; they now get it from one
  `withAccount` builder in `test/trainer_console/fakes.dart`.

### 1g. Not done

Registration still answers "taken" for a taken address. With confirmation
in place, the fix the low-findings document describes is now possible
(answer "check your inbox" either way and mail the existing owner instead),
but it changes what a user sees when they mistype their own address, and it
was not asked for here.

**The shape:** a value someone types and nobody checks is a guess. If it is
also a credential, record who proved it and how, and let only the proof
write the record.

---

## 2. A link Android checks for itself (issue #199)

### 2a. What was wrong

Since FF-SEC-003 the reset email links to an API page whose button, on
Android, is an `intent:` link naming `com.forgeform.app`. That is safe in
Chrome and Samsung Internet, which honour the package. It depends on the
browser: one that ignores `intent:` links, or a mail app with its own web view,
falls back or does nothing, and the protection is the browser's, not the
system's.

An **Android App Link** moves the check into Android. The link is an ordinary
`https` address on a host ForgeForm serves; the app declares an intent filter
for that host with `android:autoVerify="true"`; and Android, when the app is
installed or updated, fetches `https://<host>/.well-known/assetlinks.json` and
opens such links in the app only if that file names the app's package *and the
SHA-256 fingerprint of the certificate it is signed with*. No other app can be
signed with that certificate, so no other app can be verified for the host.

Nothing in the build could notice the absence. The old link worked on every
test phone, and a missing domain file fails silently: Android simply opens the
browser.

### 2b. The link

```
https://app.forgeform.de/reset#token=TOKEN
```

On the web app's own host, because a verified host must serve the file, and
because the same address then works everywhere:

| Where it is opened | What happens |
|---|---|
| Android, ForgeForm installed, host verified | Android opens ForgeForm; `_handleDeepLink` reads the token |
| Android without the app, or not yet verified | the browser opens the web app, which shows the reset screen |
| iPhone, computer | the web app shows the reset screen |

The token stays in the **fragment**, as FF-SEC-003 put it: a browser never
sends a fragment, so no request log (nginx writes none anyway, Traefik's
might) holds it.

`resetTokenFromLink` (`lib/feature/auth/data/reset_link.dart`) is the one
place that reads a reset token from a link, and reads all three shapes, because
links already mailed and builds already shipped use the older two:

- `https://app.forgeform.de/reset#token=…`: the App Link. On the web the host
  is not checked (the bundle is served from wherever it is, a review build at
  `localhost` included);
- `forgeform://reset-password?token=…`: the API page's `intent:` link;
- `/#reset=…`: the web app's address the API page opens off Android.

Off the web it accepts the `https` shape only for `kAppLinkHost`. Android would
only deliver a verified host anyway, but the function shouldn't rely on the
manifest to be right; `reset_link_test.dart` reads the manifest and checks
its host and path are the constants the code reads.

### 2c. Arriving before the router exists

`docs/trainer-invite-links.md` §4 records why an invite link is held rather
than acted on when it arrives. A reset link has the same timing problem, and
the existing code already solved it: `_pendingResetToken` is kept and
`_tryNavigateToReset` retries on the next frame until the navigator exists.
The App Link goes through the same hold. It is not held until `HomeScreen`, as
an invite is, because a reset is used signed out, where `HomeScreen` never
appears.

Three things about the web needed care:

- **`app_links` reports the page's own address on the web, twice** (its
  initial link and its stream both emit `window.location.href`). Had
  `_handleDeepLink` accepted `https` links there, one reset link would have
  pushed the reset screen three times (those two and `initState`'s own read).
  `_handleDeepLink` now returns at once on the web; `initState` reads
  `Uri.base` once, as it did for `#reset=`.
- **It must be read before the router exists.** A signed-out visitor at
  `/reset` is redirected to `/`, which drops the path and the fragment. The
  read in `_MyAppState.initState` comes first, as the invite's does
  (`docs/iphone-web-app.md`).
- **`/reset` has no screen.** Flutter on Android also hands an App Link's path
  to the router (deep linking is on by default), and on the web `/reset` is the
  page's address. Unknown, it fell to the error builder. `AppRouter`'s
  redirect now sends `/reset` to `/` for everyone, which in a browser also
  takes the token out of the address bar.

nginx rewrites unknown paths to `/index.html`, so `/reset` loads the bundle with
no change there.

### 2d. `assetlinks.json`

The file is `fittnes_tracker/web/.well-known/assetlinks.json`. Flutter copies
everything under `web/` into the bundle, dot-directories included, so it is
served from the image the E2E suite tested, like every other file of the
console. `nginx.conf` gives it its own `location = /.well-known/assetlinks.json`
with `try_files $uri =404`: Android needs the file itself, 200, as
`application/json` (from nginx's `mime.types`), and **never a redirect**. Under
`location /` a missing file would have been answered with `index.html` and a
200, an HTML page that fails verification without a word. The location has no
`add_header`, which would drop the server-level security headers
(`docs/web-hosting-dokploy.md`), and the `$uri` map already gives `.json`
`no-cache`, so a corrected file is picked up at the next verification.

### 2e. The fingerprint nobody has yet

The fingerprint is the Play **app-signing** certificate's (Play signs the
release with its own key, not the upload key), and it is only in the Play
Console. It is not available, so the file carries a placeholder,
`REPLACE_WITH_PLAY_APP_SIGNING_SHA256`, and that one string is the only thing
to change.

What stops a placeholder shipping silently, without blocking today's deploys?
The choice rested on what a placeholder costs where it is served:

- **Served with a placeholder, the file verifies nothing**, and Android opens
  the link in the browser, where the web app resets the password. Nothing
  breaks.
- **But the email must not point at the App Link yet.** On Android 12 and
  later an unverified link goes to the browser. On Android 11 and earlier it
  goes to a chooser listing every app with a matching filter, and any app can
  declare one for `app.forgeform.de`. That is the FF-SEC-003 problem again,
  on older phones.

So the switch is not the file but the API's configuration. The reset email
points at the App Link only when **`App:ResetLinkUrl`** is set (the
`RESET_LINK_URL` repository variable in `deploy.yml`); unset, it points at
the API page as before (`AuthController.ResetLinkBaseUrl`, built from
configuration in both cases, never the Host header, which
`The_link_is_never_built_from_the_Host_header_when_configured` pins). Then:

| Check | Where | What it does |
|---|---|---|
| placeholder still there | `web.yml` and `android-release.yml`, step "App Link fingerprint" | a `::warning::` on every run, never a failure |
| file malformed (bad JSON, wrong package, a fingerprint that isn't 32 upper-case hex pairs) | `test/auth/reset_link_test.dart`, run by `flutter test` in CI | fails the build |
| the switch | `RESET_LINK_URL` unset | nothing points at the link until the owner sets it |

Rejected: failing CI on the placeholder (blocks every deploy until a value the
owner can't get yet arrives), and serving the file only once filled in (a
build step to write, and it wouldn't stop anything the configuration switch
doesn't already stop).

### 2f. What the owner does

1. Play Console → **Test and release → App integrity → App signing**: copy
   the **App signing key certificate**'s SHA-256 fingerprint (`AB:CD:…`, 32
   pairs).
2. Replace `REPLACE_WITH_PLAY_APP_SIGNING_SHA256` in
   `fittnes_tracker/web/.well-known/assetlinks.json` with it. For testing a
   debug or locally signed build, add that key's fingerprint as a *second*
   entry of the array (`keytool -list -v -keystore ~/.android/debug.keystore
   -alias androiddebugkey -storepass android`); remove it again before release
   if it shouldn't stay. (Not added here: it is per machine.)
3. Push to `main`; after the deploy, check
   `curl -sI https://app.forgeform.de/.well-known/assetlinks.json` answers
   `200` and `content-type: application/json` with no redirect, and Google's
   checker:
   `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://app.forgeform.de&relation=delegate_permission/common.handle_all_urls`.
4. Install a release build with the new manifest (an internal-track build
   from Play), then on the phone:
   `adb shell pm verify-app-links --re-verify com.forgeform.app` and
   `adb shell pm get-app-links com.forgeform.app`; the domain
   `app.forgeform.de` must read `verified`.
5. Open a reset link from Gmail: it must open ForgeForm with no chooser.
6. Negative test: install a second test app whose manifest declares the same
   `https`/`app.forgeform.de`/`/reset` filter (with or without `autoVerify`).
   `pm get-app-links` for it must not show the domain verified, and the link
   must still open ForgeForm, never offer the other app.
7. Only then set the repository variable `RESET_LINK_URL` to
   `https://app.forgeform.de/reset` and redeploy the API.

The API page and its `intent:` link stay: a reset link lives 15 minutes, but
shipped builds without the new filter still need the page's scheme link, and
an unset `RESET_LINK_URL` uses it.

### 2g. What it does not do

- **iOS** has the same mechanism (Universal Links, `apple-app-site-association`),
  but there is no App Store app (`docs/iphone-web-app.md`).
- **The invite link** (`docs/trainer-invite-links.md`) still goes through the
  API page. It carries no secret worth stealing, so it gains less, and it was
  not in the issue.
- **No E2E check of the served file.** The E2E suite serves the bundle with
  its own Node server, not nginx, so it would test the wrong thing; step 3
  above checks the real host.

**The shape:** a link is safe only to the extent that whoever routes it checks
who the recipient is. A browser's check is a browser's promise; a verified App
Link is the operating system's, and it is worth having, but only once the one
fact it rests on (the certificate) is really there. Until then, the switch that
sends people to it stays off.

## 3. What the review changed

An independent review found nothing that broke the rule, and four things that
made it behave worse than it should.

**Registration could fail after it had succeeded.** `SendConfirmationLinkAsync`
saved the link's row outside its `try`, and dropped it again inside the
`catch`. Registration calls it after the account is committed, so a database
error on either save answered 500 for an account that already existed — and the
user's retry was told the email was taken. Everything the confirmation path
does is now inside the `try`, and dropping an unsent link is a best effort of
its own that logs and never throws. `A_link_that_cannot_be_saved_still_makes_the_account`
fails that save on purpose and expects a session back. The mail provider's own
timeout is still the only bound on how long registration waits for the mail.

**Old links outlived what they proved.** A link stayed live after a resend, a
confirmation and an email change. That was harmless only because nothing yet
changes the address without confirming it; but the row doesn't record which
address it was mailed to, so a future path that did would let an old link
confirm the new address. Confirming now deletes the user's other links, and a
confirmed email change deletes all of them
(`Confirming_forgets_the_users_other_links`, and the email-change test).

**The banner outlived the confirmation.** The status answer was read at start,
sign-in and registration only, and the address is usually confirmed in a
browser, so the banner stayed until the next start. While it shows, coming back
to the app now reads the status answer again (`AccessProvider.recheckStatus`,
which reads that answer and nothing else, never the store), and the banner goes
once the server says so. A confirmed account costs no request: the banner only
listens while it is shown
(`coming back to the app re-reads the status while unconfirmed`).

**Two things left as they are, on purpose.** The resend budget is counted, then
inserted, so requests in parallel can go past five by their own number; it only
ever mails the account's own address, so that is accepted. And a reset App Link
arriving while the app is already running may be handled both by `app_links`
(which opens the reset screen) and by go_router's `/reset` redirect to `/`; a
cold start is fine, but the warm case needs the on-device check already listed
in §2f before `RESET_LINK_URL` is set.

## 4. The file that was never deployed

On 22 November 2026 the Play Console's deep-link page reported
`https://app.forgeform.de/reset` as **Link not working: 1 domain failed
validation**, a week after §2 shipped with the fingerprint filled in. The
repository's `assetlinks.json` was right, and so was `nginx.conf`. Google's own
checker (the `statements:list` address in §2f) said what was wrong:

> Wrong content type … expected `Content-Type: application/json` but found
> `text/html`

`text/html` is what `location /` answers for a path that isn't a file: the
`index.html` fallback. The new `location = /.well-known/assetlinks.json` can't
answer that (a missing file there is a 404). So the server was not running the
repository's `nginx.conf`. It was running the image from before #203.

### 4a. Why nothing had deployed since #203

`web.yml` deploys only after the bundle is built and tested, and every run on
`main` since #203 (14 November) had failed at one step #203 itself added:

```
sudo apt-get install -y --no-install-recommends libsqlcipher1
E: Unable to locate package libsqlcipher1
```

`ubuntu-latest` had become `ubuntu-26.04`. Debian names a library's runtime
package after its soname, and SQLCipher 4.13 moved to `libsqlcipher.so.2`, so on
26.04 the package is `libsqlcipher2`; `libsqlcipher1` exists only up to 24.04.
The job stopped before `flutter test`, before the build and before the deploy,
so the website kept serving the 13 November console: no `assetlinks.json`, the
old nginx, and none of the web changes merged since (#203–#210).

Nothing reported it as a production problem. A failed CI run on `main` looks
the same as a failed test, and the site kept working, a week out of date.

### 4b. The fix

```yaml
- run: |
    sudo apt-get update
    sudo apt-get install -y --no-install-recommends libsqlcipher-dev
```

- **`libsqlcipher-dev`, not `libsqlcipher2`.** The `-dev` package's name has no
  soname in it, so it is the same on 24.04 and 26.04, and it depends on
  whichever runtime package the release has. Naming `libsqlcipher2` would have
  fixed today and broken again on the next soname bump.
- **It also ships the unversioned `libsqlcipher.so`.** The test opens SQLCipher
  by trying names in turn (`_loadSqlCipher` in
  `test/core/encrypted_database_test.dart`). It tried `.so.1`, `.so.0` and
  `.so`, so with only `libsqlcipher2` installed it would have found none,
  *skipped* the file tests with a message, and gone green. That is the worse
  failure: a step that fails is noticed, a test that skips isn't. The list now
  tries `libsqlcipher.so` first, then `.so.2`, `.so.1`, `.so.0`.
- **`apt-get update` first.** A hosted runner's package lists are as old as its
  image; installing from them is a second way to get "Unable to locate".

Rejected: pinning `runs-on: ubuntu-24.04`. It would have worked today, but every
other step already runs on 26.04, and the pin only postpones the same rename to
the day 24.04 is retired.

### 4c. After it deploys

Once a `web.yml` run on `main` is green and Dokploy has the new image, check
§2f step 3 again (the `curl -sI` and Google's checker), then press **Re-verify**
on the Play Console's deep-link page. Installed apps re-verify on their next
update, or with `adb shell pm verify-app-links --re-verify com.forgeform.app`.
`RESET_LINK_URL` stays unset until §2f's steps 4–6 have passed on a phone.

### 4d. The lesson

A step that installs from the operating system binds the build to that
system's names, and `-latest` moves them under you. Name the package whose
name doesn't carry a version, and look up a library by every name it might
have, the unversioned one first. And a deploy gated on CI is as fresh as the
last green run, not the last merge: when production looks older than the
repository, the first thing to check is when `main` last went green.
