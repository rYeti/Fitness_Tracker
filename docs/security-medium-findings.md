# The seven Medium findings: what an attacker needs, and what was in the way

The Medium findings of the November 2026 security review (issue
rYeti/Fitness_Tracker#188, FF-SEC-003 to FF-SEC-009) and how they were fixed.
The High findings are in `docs/security-rate-limits-and-dotnet10.md`.

A Medium finding is a real attack that needs one thing first: an installed app,
a stolen token, access to a CI run. That precondition is why each one survived
until a review. The code was correct for the user it was written for, and
nobody writes tests from the point of view of the person with the
precondition. Every section below ends with the shape of the mistake. The
instances vary; the shapes repeat.

Line references are to the commit that introduced this document.

| § | Finding | What an attacker needed | Fixed by |
|---|---|---|---|
| 1 | FF-SEC-007 | control of one community GitHub Action | pinning every action to a commit |
| 2 | FF-SEC-004 | nothing (the form is public by law) | a per-address cap and a honeypot |
| 3 | FF-SEC-005 | an access token, briefly | password plus a confirmed link |
| 4 | FF-SEC-003 | an app on the victim's phone | a link only ForgeForm can open |
| 5 | FF-SEC-008 | a free account | caps on batch size, body size and rate |
| 6 | FF-SEC-006 | view access to the GCP project, or the deploy key | Secret Manager and Workload Identity, switchable |
| 7 | FF-SEC-009 | a script in the page, or the browser profile | a key the page can use but not read |

---

## 1. A tag is a promise someone else can break (FF-SEC-007)

`uses: r0adkll/upload-google-play@v1` reads like a version. It is a pointer:
whoever controls that repository, or their stolen account, can move `v1` to
new code. The next release run executes it in a job that has just decoded the
upload keystore to disk and holds the Play service-account JSON. That is how
the 2025 `tj-actions/changed-files` compromise reached thousands of
repositories.

Every `uses:` now names a 40-character commit with its version in a comment.
Each SHA is what the major tag pointed at on the day of the change (checked
with `git ls-remote`), so nothing that runs changed. `.github/dependabot.yml`
proposes new SHAs weekly, and a person reads each one before it runs. `api.yml`
and `deploy.yml` had no `permissions:` block, so their token got the
repository's default scope. Both now declare `contents: read` (plus
`id-token: write` for the deploy, §6).

Not done: replacing `upload-google-play` with a script of our own, so the Play
key never meets community code. Pinning removes the moving part; the code it
pins was still written by someone else.

(Done since, in issue #201: the release job now runs only GitHub's own
`actions/*`, and the upload is `.github/scripts/play-publish.sh`. See
`docs/android-release.md`, "The upload is our own script".)

**Why nothing said anything.** A tag that moves produces a green run. That is
the attack.

> **A dependency you name by a label is a dependency on whoever can move the
> label.**

---

## 2. A form the law makes public (FF-SEC-004)

`POST api/cancellation` is anonymous because §312k BGB requires a cancellation
button nobody has to sign in to (`docs/legal-compliance-eu-de.md` §20b). It
emailed a confirmation, quoting the name, account and reason the sender typed,
to whatever address the form gave. That made it a way to send ForgeForm-branded
email with any text to anyone, from the same Gmail sender that delivers
password resets. A sender reported for abuse stops delivering those too.

The review suggested two steps that the statute rules out:

- **Send the confirmation to the registered address instead.** §312k(4)
  requires confirming to the address the consumer gave ("auf elektronischem
  Wege in Textform"), and the form must ask for it.
- **Leave the free text out.** §312k(4) also requires confirming the
  declaration's *content* together with the date and time it arrived.

So the content and the address stay, and what changed is how often and for
whom:

- `CancellationConfirmationLimiter` gives each address three confirmations a
  day, keyed on the parsed mailbox in lower case, so `Victim@Example.com` and
  `victim@example.com` share one budget. It shares `KeyedBudget` with the
  login budget from FF-SEC-001.
- A honeypot field named `website` sits in a `hidden` wrapper on both form
  pages, out of sight and out of the accessibility tree. A script that fills
  every input fills it too.
- **Neither one ever drops a declaration.** Over the cap, or with the honeypot
  filled, the operator's copy is still sent first, with a line saying why no
  confirmation went out. The consumer sees the record on the page and is asked
  to save it, exactly as when the confirmation email fails. A real person
  caught by either still has their cancellation recorded.
- The confirmation now says its text was typed into the form, and that
  ForgeForm never asks for payment details or passwords by email.

`CancellationTests` covers both limits and the new wording.

**Why nothing said anything.** Every test sent a real customer's cancellation,
and that path was right. The abuse path was the same path, used by someone
else.

> **When the law fixes what a message must say, limit who can make you send
> it.**

---

## 3. The email address is a credential (FF-SEC-005)

Changing the password needed the current password. Changing the email needed
only an access token, and the email address is what password reset mails.
So a token, even one lifted from a console left open on a gym PC for a
minute, became a permanent takeover: change the address, ask for a reset, set
a password. The owner got no message, and no session ended.

### 3a. The flow

```
app ── POST api/Auth/email-change {currentPassword, newEmail} ──▶ API
        password checked; EmailChangeTokens row (hash only, 24 h)
        new address: "open this link"     old address: "this was requested"
new mailbox ── GET  api/Auth/confirm-email?token= ──▶ a page with a button
           ── POST api/Auth/confirm-email (form) ──▶ Email switched, every
                                                     refresh token revoked
```

- `PUT api/Auth/profile` still takes `Email`, because every shipped app sends
  it. A *different* address now answers 400 `email_change_needs_confirmation`.
  The same address, whatever its case or spacing, saves as before.
- **The link applies nothing on GET.** Mail providers open links to scan them.
  If the new address was mistyped and belongs to a stranger, a GET that
  applied the change would have their scanner confirm it for them, and their
  inbox would then receive the account's resets. A button needs a person.
- **Changing or resetting the password cancels a pending change.** That is what
  the notice to the old address tells the owner to do, and without the cancel
  the advice would do nothing: someone holding the password could still click
  the link.
- The address is checked for "already taken" when the change is asked for and
  again when it is applied, because someone may have registered with it in
  between. A failed save on the unique index answers the same way.
- `RetentionSweeper` drops expired links, as it does reset tokens.

### 3b. In the app

The account screen compares the field with the stored address. If they differ,
it asks for the password in a dialog, saves the rest of the profile with the
*old* address, then calls `email-change`. The field goes back to the old
address with a snackbar naming where the link went, because the address really
hasn't changed yet. `EmailChangeFailure` turns the API's codes into German and
English text, and `localized_errors_test.dart` covers it.

### 3c. Not done

Registration still doesn't confirm the address. Doing that properly means a
"confirm your email" banner, a resend button, and a rule that resets go only
to confirmed addresses, which needs every existing account marked confirmed
first. It is a separate change. (Done since, with the gentle rule: resets still
go to an unconfirmed address. See `docs/email-confirmation-and-app-links.md` §1.)

**Why nothing said anything.** The profile endpoint did what its name says:
it updated the profile. Nothing in the type system marks one field of a DTO
as more dangerous than the others.

> **A field that recovers an account is a credential, wherever it is stored.
> Change it the way you change the password.**

---

## 4. A scheme anyone can claim (FF-SEC-003)

The reset email linked to an API page that redirected to
`forgeform://reset-password?token=…`. A custom scheme belongs to nobody. Any
app can declare an intent filter for `forgeform`, and Android either asks the
user which app to use or picks one. An app built to collect that token gets a
live reset token and the account. The token was also in a query string, which
Cloud Run's request log keeps.

The invite flow had already moved to an `https` page for a related reason
(`docs/trainer-invite-links.md`), and that page had the answer:

- **On Android the button is an `intent:` link naming the package:**
  `intent://reset-password?token=…#Intent;scheme=forgeform;package=com.forgeform.app;…`.
  Chrome delivers it to that package and no other. When ForgeForm isn't
  installed, it opens `S.browser_fallback_url`, the web app.
- **Elsewhere** (an iPhone, which has no app, or a computer) the button opens
  the web app at `/#reset=TOKEN`. `_MyAppState.initState` reads it from
  `Uri.base` the way it reads `?invite=`, and shows `ResetPasswordScreen`.
- **The token is in the fragment.** The email's link is
  `…/reset-password-redirect#token=…`, and browsers never send a fragment to a
  server, so no request log holds the token. A server page can't read a
  fragment either, so the page has a few lines of script. The script reads the
  token, builds the button's link with `encodeURIComponent`, and clears the
  page's own address (`history.replaceState`) so the browser history doesn't
  keep it. It also reads `?token=`, for a link mailed before the change, which
  lives for 15 minutes. The server writes only constants and its own
  configuration into the page, never the token.

The script was run in Chromium against the real page. A token with `+`, `/`
and `=` survives both routes, including the double encoding inside the
fallback URL, and a link with no token shows its message instead of a button.

Not done: Android App Links (`assetlinks.json` with the Play signing
certificate's fingerprint, and an `autoVerify` `https` intent filter). They
would also cover a browser that ignores `intent:` links. The package-named
intent needs neither a domain file nor a fingerprint, and Chrome and Samsung
Internet, the browsers a Gmail link opens in on Android, honour it. (Built
since, waiting only for the fingerprint: `docs/email-confirmation-and-app-links.md` §2.)

**Why nothing said anything.** On a test phone, ForgeForm is the only app that
claims `forgeform://`, so the redirect always worked.

> **A deep link is addressed to a name, not a recipient. Name the recipient.**

---

## 5. A free account is a resource budget (FF-SEC-008)

The sync batch routes took `List<…>` bodies with no length limit, and several
run a query and an insert per item. Kestrel accepted 30 MB. The only rate
limits were on anonymous routes. One free account could hold the database's
connection pool, and a script could flood a phone with chat pushes.

- **`[BatchLimit]`** (`RequestLimits.cs`) refuses a collection body over 500
  items with 400 `batch_too_large` before the action runs. It is on all nine
  actions that bind a list from the body. 500 is far above anything the app
  sends (a session's sets, a meal's foods and a plan's workouts number in the
  tens), and it has to be. A dirty row the API refuses never leaves the phone
  (`docs/sync-architecture.md`), so a cap a real user can reach is a device
  that stops syncing.
- `RequestLimitTests.Every_action_that_takes_a_list_body_carries_the_batch_limit`
  finds every controller action with a `[FromBody]` collection by reflection
  and fails for one without the attribute. It was checked by removing one
  attribute and watching it fail. A per-action attribute is opt-in, so the
  test is what makes it a rule.
- JSON bodies are capped at 1 MB (`MaxRequestBodySize`). The one route that
  takes a file's bytes, the local attachment store's PUT, keeps 64 MB.
- A **global limiter** gives each signed-in user 600 requests a minute. It
  runs after `UseAuthentication`, so it knows the user; anonymous requests
  pass through to their per-IP policies. A 429 is an ordinary per-row failure
  to the app: the row stays dirty for the next run.
- **`ChatSendLimiter`** allows 60 sends per user per minute in
  `SendMessageV2`, checked before anything is stored or queued. A refused send
  stays in the outbox and is shown as failed until the retry, so an outbox
  replayed after a long time offline spills into the next minute instead of
  being lost.

**Why nothing said anything.** Every controller test in the suite calls the
action method directly. That runs no filter, no body limit and no limiter, so
each of them would have passed a 200,000-item batch. That is why the new
tests use a real pipeline (`TestServer`) or the filter itself.

> **Every input a client controls is a budget someone else will spend for
> you. Name the size; the default is "whatever fits".**

---

## 6. Secrets that are only as secret as the console (FF-SEC-006)

`gcloud run deploy --set-env-vars` wrote the database URL, the JWT signing
key, the Stripe key, the Gmail refresh token, the R2 keys and the FCM service
account into the revision in plain text. Anyone with view access to the Cloud
Run service could read them, and every old revision keeps its copy. The JWT
key alone lets its holder sign a token for any user id. GitHub signed in to
Google with `GCP_SA_KEY`, a key that never expires and works from anywhere.
And the secrets were expanded straight into the shell script
(`${{ secrets.X }}` inside `run:`), so a value containing a quote or `$(` would
have become part of the command.

### 6a. What changed, and why it switches

The fix needs things only the project owner can make in the GCP console. A
workflow that simply used them would fail every deploy until then. So both
halves switch on repository variables, and nothing changes until each is set:

| Variable | Effect |
|---|---|
| `GCP_WORKLOAD_IDENTITY_PROVIDER`, `GCP_DEPLOY_SERVICE_ACCOUNT` | authenticate with GitHub's OIDC token instead of `GCP_SA_KEY` |
| `GCP_SECRET_MANAGER` = `true` | each sensitive value is a `--set-secrets` reference; its GitHub secret is not read |

One helper in the deploy script, `secret SETTING SECRET_ID VALUE`, carries
every sensitive value. In Secret Manager mode it adds `SETTING=SECRET_ID:latest`
if the secret exists (`gcloud secrets describe`); otherwise it adds the GitHub
value, as before. Either way it fails when there is nothing to add, so the
optional settings (R2, Stripe, FCM, RevenueCat) keep their existing warnings
in both modes. The two required ones, the database and the JWT key, stop the
deploy before anything is changed.

Every value now reaches the script through `env:` and is quoted as `"$VAR"`,
in both modes. The script was run in both modes against a stubbed `gcloud`.
In legacy mode a value containing `$(x)"` passed through literally. In Secret
Manager mode, references came out and no values did. A missing `jwt-key`
stopped the deploy even with a leftover `JWT_KEY` GitHub secret present.

### 6b. Setting it up

The secrets the helper looks for:

| Cloud Run setting | Secret Manager id | GitHub secret it replaces |
|---|---|---|
| `ConnectionStrings__DefaultConnection` | `database-url` | `DATABASE_URL` |
| `Jwt__Key` | `jwt-key` | `JWT_KEY` |
| `Gmail__ClientSecret` | `gmail-client-secret` | `GMAIL_CLIENT_SECRET` |
| `Gmail__RefreshToken` | `gmail-refresh-token` | `GMAIL_REFRESH_TOKEN` |
| `RevenueCat__WebhookAuthHeader` | `revenuecat-webhook-auth-header` | `REVENUECAT_WEBHOOK_AUTH_HEADER` |
| `Fcm__ServiceAccountJsonBase64` | `fcm-service-account-base64` | `FCM_SERVICE_ACCOUNT_BASE64` |
| `Attachments__R2__SecretAccessKey` | `r2-secret-access-key` | `R2_SECRET_ACCESS_KEY` |
| `Stripe__SecretKey` | `stripe-secret-key` | `STRIPE_SECRET_KEY` |
| `Stripe__WebhookSecret` | `stripe-webhook-secret` | `STRIPE_WEBHOOK_SECRET` |
| `RevenueCat__SecretApiKey` | `revenuecat-secret-api-key` | `REVENUECAT_SECRET_API_KEY` |
| `RevenueCat__V2SecretApiKey` | `revenuecat-v2-secret-api-key` | `REVENUECAT_V2_SECRET_API_KEY` |

The issuer, audience, Gmail client id and sender, R2 account, bucket and
access key id, and FCM project id are not secret on their own and stay as
they are.

**Secret Manager first.** Run this in Cloud Shell, with your project id:

```bash
PROJECT=<project id>; REGION=europe-west3
gcloud services enable secretmanager.googleapis.com --project "$PROJECT"
# One per row above; printf '%s' adds no trailing newline. In Frankfurt, like the service.
printf '%s' '<value>' | gcloud secrets create jwt-key --project "$PROJECT" \
  --replication-policy=user-managed --locations="$REGION" --data-file=-
# The identity the service runs as (empty output means the default compute account,
# <project number>-compute@developer.gserviceaccount.com) may read the values:
RUNTIME_SA=$(gcloud run services describe fittracker-api --region "$REGION" \
  --project "$PROJECT" --format='value(spec.template.spec.serviceAccountName)')
gcloud secrets add-iam-policy-binding jwt-key --project "$PROJECT" \
  --member="serviceAccount:$RUNTIME_SA" --role=roles/secretmanager.secretAccessor
# The identity that deploys may see that a secret exists (metadata, never the value):
gcloud projects add-iam-policy-binding "$PROJECT" \
  --member="serviceAccount:<deploy service account>" --role=roles/secretmanager.viewer
```

Then set the repository variable `GCP_SECRET_MANAGER` to `true`, run **Deploy
to Cloud Run** by hand, and check that
`gcloud run services describe fittracker-api --region europe-west3` lists
`secretKeyRef`s and no values. Then delete the GitHub secrets in the right-hand
column. The first deploy turns names that were plain variables into secret
references in one command. `--set-env-vars` replaces the whole variable list,
which allows that, and on 12 November 2026 it did so with no extra step.

How it went on 12 November 2026: Workload Identity first (both keys of
`github-actions@` deleted), then Secret Manager. One of those keys was also
`PLAY_SERVICE_ACCOUNT_JSON`, which nothing here recorded, and the next Play
release failed at sign-in (`docs/android-release.md`, "The first real run: a
key Google doesn't hold"). Before deleting a key, check every place that might
hold it, Play Console's users included. The values were copied from the
live service into Secret Manager by a script that read the revision's own
environment, so no value was ever shown or typed. Then rotation, and then every
old revision was deleted. Two lessons from that run:

- `gcloud run revisions delete` takes **one** revision per call, so a cleanup
  loop passes them one at a time (`xargs -n 1`).
- A rolled key that fails in the app is not necessarily the key. A refusal that
  quotes a business rule means the key worked. Here, the first checkout after
  the Stripe roll failed because of an account default unrelated to the
  rotation (`docs/legal-compliance-eu-de.md` §8c, *Who sells*).

**Then rotate.** Every old revision still holds the old values in plain text.
Issue new ones and add them as new versions (`gcloud secrets versions add`):
a new JWT key (it signs only access tokens, so it costs everyone at most an
hour's session), the database password, a rolled Stripe key and webhook
secret, a new Gmail refresh token, a new R2 key pair, and a new FCM service
account key. Then delete the old revisions
(`gcloud run revisions list` / `delete`).

**Workload Identity next:**

```bash
NUMBER=$(gcloud projects describe "$PROJECT" --format='value(projectNumber)')
gcloud services enable iamcredentials.googleapis.com --project "$PROJECT"
gcloud iam workload-identity-pools create github --project "$PROJECT" --location=global
gcloud iam workload-identity-pools providers create-oidc github --project "$PROJECT" \
  --location=global --workload-identity-pool=github \
  --issuer-uri=https://token.actions.githubusercontent.com \
  --attribute-mapping=google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref \
  --attribute-condition="assertion.repository=='rYeti/Fitness_Tracker' && assertion.ref=='refs/heads/main'"
gcloud iam service-accounts add-iam-policy-binding <deploy service account> --project "$PROJECT" \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/$NUMBER/locations/global/workloadIdentityPools/github/attribute.repository/rYeti/Fitness_Tracker"
```

Set `GCP_WORKLOAD_IDENTITY_PROVIDER` to
`projects/<number>/locations/global/workloadIdentityPools/github/providers/github`
and `GCP_DEPLOY_SERVICE_ACCOUNT` to the deploy account's email, then run the
deploy. Once it passes, delete the key itself
(`gcloud iam service-accounts keys list` / `delete`) and the `GCP_SA_KEY`
secret. The attribute condition limits the exchange to this repository's
`main`, which is where the deploy runs, including a manual run started from
`main`.

**Why nothing said anything.** A plain env var and a secret reference look the
same to the application, and the deploy succeeds either way. The exposure is
in who can read the console, which no test of this repository can see.

> **A secret is as secret as the most widely granted way to read where it
> ends up.**

---

## 7. The browser has no keychain (FF-SEC-009)

On a phone, `flutter_secure_storage` is the Keychain or the Android Keystore.
On the web it is `localStorage`, encrypted with a key that is also kept in
the browser. Encryption next to its own key protects against nothing that runs
in the page, and nothing from someone who has the browser profile. The
Trainer Console is the web build, used on shared studio computers. What lay
there was a 30-day refresh token and the chat private key, which deliberately
survives sign-out (`docs/chat-encryption.md`).

### 7a. The chat key: usable, not readable

WebCrypto can make a key **non-extractable**. The page can derive with it,
but neither script nor anyone else can export it. IndexedDB stores the key
object itself; the key material stays inside the browser. The `webcrypto`
package can't do this: its keys are always extractable, and it keeps its
`CryptoKey` to itself. So the private key went behind a small seam.

| | Mobile, desktop, VM tests | Web |
|---|---|---|
| Where | JWK in the keystore, as before | `CryptoKey` in IndexedDB (`forgeform_chat`/`keys`) |
| File | `chat_identity_key_jwk.dart` | `chat_identity_key_web.dart` (`crypto.subtle`) |
| `deriveBits(peer)` | `EcdhPrivateKey.deriveBits` | the peer's public JWK imported, then `subtle.deriveBits` |

`ChatIdentityKey` has one method, `deriveBits(peer)`, because that is the only
thing the chat ever does with its private key. `ChatKeyStore` calls four
functions (`loadIdentity`, `generateIdentity`, `storeIdentity`,
`deleteIdentity`), and a conditional export picks the platform's file, as
`attachment_opener.dart` does. The push background isolate is mobile only and
keeps the JWK path unchanged.

**An existing browser keeps its identity.** If IndexedDB holds no key but the
vault holds the JWK an older build wrote, `loadIdentity` imports it as
non-extractable, stores it, and deletes the JWK. It is the same key pair, so
everything this browser could decrypt before, it still can. A fresh key
instead would have cost every web user their chat history in that browser.

**The key still survives sign-out.** The review suggested deleting it on web
sign-out. A new key can't read anything sent before it, so every sign-out
would have permanently cost that browser the chat history, which is the
reason the key survives sign-out on mobile. Non-extractable changes the
trade. What stays behind on a shared computer can't be read out of the
browser, and using it to decrypt still needs messages, which need a
signed-in session. The owner chose to keep it.

`chat_identity_key_web_test.dart` runs in Chromium
(`flutter test --platform chrome test/chat/chat_identity_key_web_test.dart`)
and checks four things:

- a web key agrees with a peer's key;
- it survives a reload and can't be exported;
- an older build's JWK moves over as the same key;
- deleting it removes it from IndexedDB.

CI runs only the VM tests, which cover the JWK path. The file is marked
`@TestOn('browser')` so the VM skips it.

### 7b. The session: a day, renewed by use

A refresh token issued to a browser now lives 24 hours, and each refresh
issues a new one with another 24. An open console stays signed in; one left
alone for a day asks for the password again. The app keeps 30 days.

How the API tells them apart: a browser sends `Origin` on every call to the
API, which is another origin, and the native app doesn't. That needed no
client change and covered the already deployed web bundle. A client can
fake the header, but that only shortens its own session.
`RefreshTokens.Browser` records the answer at sign-in, and each rotation
inherits it from the token it replaces. The header is not asked again, so
dropping it at refresh time doesn't buy a month (`BrowserSessionTests`).
`AuthService` reads the header through an optional `IHttpContextAccessor`, so
the existing test constructions didn't change.

Not done: a refresh token in an `HttpOnly` cookie, which script can't read at
all. That is the real fix for the token. It means changing CORS credentials,
the refresh interceptor and the sign-out flow, and it is the next step.

**Why nothing said anything.** `FlutterSecureStorage()` has the same API on
every platform and returns the same values on every platform. The name
promises what only some platforms provide, and nothing at the call site says
which.

> **A storage API that works the same everywhere is telling you its interface,
> not its guarantees. Ask each platform what it actually protects against.**

---

## 8. The pattern

Six of the seven had the same blind spot: every test, and every manual check,
was made by the intended user.

- The intended user is the only app claiming `forgeform://` (§4).
- They send ten sets, not 200,000 (§5).
- They type their own email into the cancellation form (§2).
- They are the one holding their token (§3).
- On their phone, the keystore is real (§7).
- They trust the maintainer of a tag (§1).

A test suite written from that side can be complete and still prove nothing
about the person with the precondition. The useful habit is to write one test
per finding from the other side, and each section above names it: the second
app, the oversized batch, the stranger's address, the token without the
password, the browser.

What is left from these findings:

- FF-SEC-005: confirming the address at registration (§3c).
- FF-SEC-003: Android App Links (§4).
- FF-SEC-009: a cookie-held refresh token (§7b).
- FF-SEC-006: switching on the two variables and rotating every value (§6b).
- FF-SEC-007: replacing the Play upload action with a script of our own (§1).

The Low findings (issue #189) overlap these in places: FF-SEC-010 (tokens in
URLs) is closed for the reset link by §4, but not for the SignalR hub's
`?access_token=`.
