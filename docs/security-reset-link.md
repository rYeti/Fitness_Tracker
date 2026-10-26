# The password-reset link: who else can open it

A decision memo, not a change record. A security audit raised the possibility that
the password-reset token reaches the app over a link that any other app on the
phone can also claim. This document says what could be confirmed without a
device, lays out the two ways to close the hole with what each one costs, and
recommends one. **Nothing in production code has changed.** Both fixes need a
decision only the owner can make: one needs a hosting choice, the other changes
who can reset a password. The only code this commit adds is a characterization
test that pins today's behaviour, so whichever fix is chosen has to change it on
purpose.

Line references are to the commit that introduced this document.

---

## 1. How a reset travels today

```
 app: Forgot password ──POST api/Auth/forgot-password {email}──▶ API
                                                                  │ mints 32 random bytes,
                                                                  │ stores SHA-256, 15 min
                                                                  ▼
 email:  https://<App:PublicBaseUrl>/api/Auth/reset-password-redirect?token=RAW
                                                                  │ user taps it
                                                                  ▼
 browser ──GET reset-password-redirect──▶ API ──302──▶ forgeform://reset-password?token=RAW
                                                                  │
                                         the OS picks an app that declares "forgeform"
                                                                  ▼
 app: ResetPasswordScreen(token) ──POST api/Auth/reset-password {token, newPassword}──▶ 200
```

The pieces, in the code:

| Step | Where |
|---|---|
| Link built from `App:PublicBaseUrl` | `AuthController.ForgotPassword`, `FitTracker.Api/Controllers/AuthController.cs:183` |
| Token minted, hash stored, link emailed | `AuthService.ForgotPasswordAsync`, `FitTracker.Api/Services/AuthService.cs:227` |
| 302 to the custom scheme with the raw token | `AuthController.ResetPasswordRedirect`, `AuthController.cs:206-209` |
| Android claims the scheme (no `autoVerify`, no host) | `fittnes_tracker/android/app/src/main/AndroidManifest.xml:25-30` |
| iOS claims the scheme | `CFBundleURLSchemes` in `fittnes_tracker/ios/Runner/Info.plist:50-58` |
| App accepts any `forgeform://reset-password?token=` | `_MyAppState._handleDeepLink`, `fittnes_tracker/lib/main.dart:557` |
| Reset needs the token and a new password, nothing else | `ResetPasswordRequestDto`, `AuthService.ResetPasswordAsync` (`AuthService.cs:268`) |

The token itself is handled well since `docs/legal-compliance-eu-de.md` §17: it is
stored hashed, redeems once, lives fifteen minutes, and a reset revokes every
refresh token. The weakness is not the token. It is the last hop, where the token
leaves the browser and the operating system decides which app receives it.

## 2. What was validated, and what could not be

The audit's plan was to install a second dummy app that also declares
`forgeform://` on an emulator and watch which app the link opens. No emulator was
available, so the operating-system half is **not reproduced here**. What source and
an API test can show, they do.

`FitTracker.Api.Tests/ResetLinkCharacterizationTests.cs` drives the real controller
end to end against the test database:

1. `forgot-password` emails `https://api.example/api/Auth/reset-password-redirect?token=…`.
2. `reset-password-redirect` with that token answers a plain `RedirectResult` whose
   scheme is `forgeform` and whose query is the raw token.
3. `ResetPasswordRequestDto` has exactly two properties, `Token` and `NewPassword`.
4. `reset-password` with just the token and a password chosen by "whoever got the
   link" answers 200, and that password then signs in.

It passes against the current code, which is the point: it is named
`Current_behaviour_…` and its class summary says it is a characterization. When the
fix lands, steps 2 and 3 are the assertions that should break.

What the platforms do with an unverified custom scheme is documented behaviour, not
something this commit measured:

* **Android.** A custom scheme cannot be verified. Any app may declare
  `<data android:scheme="forgeform"/>`; when two do, the user gets a chooser that
  shows each app's label, and a malicious app can call itself "ForgeForm". If the
  user ever ticked "Always", the other app gets it silently.
* **iOS.** Two apps registering the same scheme is undefined: the system picks one,
  and Apple's own documentation says not to rely on which.

So the threat is a co-installed app that wants this account, and a user who taps a
reset link. It is not remote: the attacker's code has to be on the victim's phone.
That bounds the severity, but a fitness app holds health data
(`docs/legal-compliance-eu-de.md` §7), and "another app took over my account" is
an Art. 32 conversation nobody wants to have.

Two side observations from the same reading, both outside this memo's decision:

* **The token sits in a GET query string on the API** (`reset-password-redirect?token=`),
  so it is in Cloud Run's request log for as long as that log is kept. It is
  single-use and expires in fifteen minutes, which limits what a log reader can do,
  but either fix below is a chance to stop sending it there.
* **A reset requested from a desktop browser has nowhere to land.** The web console
  offers "Forgot password" (`login_screen.dart:194`), the email link redirects to
  `forgeform://`, and a desktop has no handler for it. Read from source only, not
  tried in a browser. Option A fixes this as a side effect; option B does not.

## 3. Why nothing caught it

There is nothing for a compiler or a test to catch: every step does exactly what
it was written to do, and the reset works. The weakness lives in a property of the
*operating system* — who else may claim a scheme — that no unit test runs against
and no type expresses. The existing tests (`A_reset_token_is_stored_hashed_and_still_redeems_once`)
check what the server does with a token it is handed, which was the right question
for the plaintext-token bug and is the wrong one here. The general lesson: **a
credential's journey ends where it is handed to something you do not control, and
a test that only covers your own endpoints stops one hop short of that.** A custom
URL scheme is such a hand-off. So is a push payload, a clipboard write, or a share
intent.

## 4. Option A — verified links (App Links / Universal Links)

The email carries an `https` link on a domain ForgeForm controls. That domain
publishes a file naming the one app allowed to open its links, signed by the
app's certificate (Android) or team (iOS). The OS checks the file at install time
and then opens matching links **only** in that app. Another app cannot pass that
check, because it cannot be signed with ForgeForm's key. Where the app is not
installed, or verification failed, the link opens in the browser, never in a
chooser.

### The decision it needs: which domain

The link domain is baked into every build's manifest and entitlements, so it must
be one that will not move. Candidates:

| Domain | For | Against |
|---|---|---|
| `forgeform.com` (the Netlify site in `website/`) | Already owned and hosted; static files are all it needs; stable | The site's CSP is `connect-src 'none'; form-action 'none'`, so its fallback page can only explain, not reset |
| `app.forgeform.com` (the web console) | Its fallback page could *be* a reset form, which also fixes desktop resets | The web host "hasn't been chosen" (CLAUDE.md); can't ship until it is |
| The API's `*.run.app` address | Exists today; the API could serve the two files itself | Google-generated and region-specific; moving to a custom domain later means a new app build and stranded old ones |

### Files it changes

| File | Change |
|---|---|
| `website/.well-known/assetlinks.json` (new) | `com.forgeform.app` with the SHA-256 of the **Play App Signing** key (from the Play Console, not the upload key), plus the upload/debug key if test builds should verify |
| `website/.well-known/apple-app-site-association` (new) + `website/_headers` | `applinks` entry for `<TEAMID>.<bundle id>`, path `/reset*`; served as `application/json`, no redirect |
| `website/reset/index.html` (new) | Browser fallback: "open this on the phone where ForgeForm is installed" (or the web reset form, if the domain is the web app). **It must not redirect to `forgeform://`**, or the hole reopens for anyone who lands there |
| `AndroidManifest.xml` | Second intent filter: `android:autoVerify="true"`, `scheme="https"`, the host, `pathPrefix="/reset"` |
| `ios/Runner/Runner.entitlements` (new) + `project.pbxproj` | `com.apple.developer.associated-domains = applinks:<domain>`; `CODE_SIGN_ENTITLEMENTS`. The bundle id is still `com.example.fittnesTracker` and no team is set, so iOS needs its real identity first |
| `lib/main.dart` `_handleDeepLink` | Accept `https://<domain>/reset?token=` (and, for one release, the old scheme) |
| `AuthController.ForgotPassword` | Build the link from a configured reset URL instead of the API's redirect; consider a fragment (`#token=`) so the token never reaches any server log |
| `AuthController.ResetPasswordRedirect` | Keep for one release (emails already sent live 15 minutes), then delete |
| Tests | The characterization test's redirect assertions become "the emailed link is `https` on the configured host and never `forgeform`"; a test that `assetlinks.json` parses and names `com.forgeform.app` |

### Costs

* **Cross-device:** unchanged. The link works on whichever device has the app, or
  falls back to the browser page. Nobody loses a way to reset.
* **Older builds:** an installed build without the new intent filter opens the
  `https` link in the browser and lands on the fallback page, which cannot bounce
  it to `forgeform://` (that would keep the hole). Those users must update the app
  (or use the web console, if it hosts the form) to reset. In practice Play
  auto-updates most of them; the fallback page should say "update ForgeForm".
* **Operations:** the fingerprint in `assetlinks.json` must match Play's signing
  key; get it wrong and every Android 12+ device silently opens the browser
  instead. Check it with Google's Digital Asset Links tester before release.
* **No API schema change, no migration.**

## 5. Option B — bind the token to the install (PKCE-style verifier)

The app makes a random verifier when the user asks for a reset, keeps it, and
sends only its SHA-256 (the challenge) with `forgot-password`. The server stores
the challenge beside the token. `reset-password` then needs the token *and* the
verifier. An app that intercepts the link has the token but not the verifier,
which never left ForgeForm's storage.

### Files it changes

| File | Change |
|---|---|
| `DTOs/ForgotPasswordRequestDto.cs` | Optional `CodeChallenge` (nullable: shipped builds don't send it) |
| `DTOs/ResetPasswordRequestDto.cs` | Optional `CodeVerifier` |
| `Models/PasswordResetToken.cs` + a migration | `ChallengeHash` column, nullable |
| `IAuthService` / `AuthService.ForgotPasswordAsync`, `ResetPasswordAsync` | Store the challenge; when one is stored, refuse a reset whose verifier doesn't hash to it, with a code the app can translate (`reset_other_device`) |
| `AuthController` | Pass both through |
| `auth_repository.dart`, `auth_provider.dart`, `forgot_password_screen.dart` | Generate the verifier, persist it in secure storage (the app may be killed while the user reads their email), send the challenge |
| `reset_password_screen.dart` + `intl_en.arb`/`intl_de.arb` | Send the verifier; on `reset_other_device` explain and offer "send a new link to this device" |
| Tests | Valid token + missing/wrong verifier is refused; valid token + right verifier resets; a token minted without a challenge still resets (older builds) |

### Costs

* **Cross-device: this is the real cost.** Asking on the phone and opening the
  email on a tablet, or asking on the web console and opening the email on the
  phone, is refused. The fallback is "request a new link from this device", one
  more email round trip. Reinstalling the app between request and tap loses the
  verifier the same way.
* **Older builds:** they send no challenge. To keep them working the server must
  accept a challenge-less token, so they stay exactly as exposed as today until a
  later release makes the challenge mandatory, which in turn breaks reset on
  whatever old builds remain.
* **It binds the token to whoever *asked*, not to ForgeForm.** A malicious app that
  knows the victim's email can call `forgot-password` itself with its own
  challenge. The victim gets a reset email they didn't ask for; if they tap it
  anyway and pick the impostor in the chooser, the impostor holds both halves.
  The attack needs one more mistake from the user than today, but the chooser is
  still there.
* **Doesn't help desktop.** The link still ends at `forgeform://`.
* A schema change and a migration on a security-sensitive table.

## 6. Recommendation

**Option A, on `forgeform.com`**, with a static fallback page that explains and
links to the store. It removes the chooser itself rather than making it less
useful to an attacker, keeps cross-device resets working, needs no schema change,
and stops the token appearing in the API's request log if the link uses a
fragment. Move the fallback to the web app's domain later only if the owner wants
browser resets; that is a second, independent decision.

Option B is the right choice only if no domain can be committed to the app
builds now. If so, ship it with the challenge optional and plan the release that
makes it mandatory.

**Decision needed from the owner:**

1. Which domain carries reset links (A), or that none can be committed yet (B).
2. For A on iOS: the real bundle id and Apple Team ID, which the project doesn't
   have yet (`com.example.fittnesTracker`, no `DEVELOPMENT_TEAM`).
3. For A: whether a user on an old build who lands on the fallback page is told to
   update (recommended) or is still bounced to `forgeform://` for a transition
   period (keeps the hole open for that period).
