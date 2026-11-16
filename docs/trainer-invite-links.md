# Invite links: joining a trainer without typing a code

> **Note (2026-11-16):** `InviteLinkTests` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

Until this change a client joined their trainer by typing twelve hexadecimal
characters. The trainer minted a code in the console, sent it by WhatsApp or
email, and the client copied it into Settings → Join a trainer. The market
review (`founder/market-analysis.md`, item 3) put it plainly: every step a
client takes before their first log loses some of them, and a link that opens
the store or the app with the code filled in removes the typing. Trainerize,
Everfit and Kahunas all invite by link.

This document explains how the link works, why it is built the way it is, and
what it deliberately leaves out.

## 1. What a trainer sends

The invite sheet now has two buttons under a fresh code: **Copy link** and
**Copy code**. The link is

```
https://<api host>/api/TrainerClient/join-link/A3F2B891C7E4
```

built in the console from `serverUrlDefault` (`invite_client_sheet.dart`,
`_inviteLink`). Opening it shows a small page served by the API
(`TrainerClientController.JoinLink`):

| Who opens it | The big button does | Also on the page |
|---|---|---|
| Android, app installed | opens ForgeForm on the join screen, code filled in | |
| Android, app not installed | opens the Play Store listing | "open this link again once it's installed" |
| iPhone with the app | opens ForgeForm on the join screen | |
| Desktop, iPhone without the app, an in-app browser that blocks app links | nothing useful | the code, to type |

The code itself stays on the page in every case. Whatever fails, the client is
never worse off than before the link existed.

## 2. Why an `https` page, and not a `forgeform://` link

The app has had a custom URL scheme for a while: the password reset email
reaches the app through `forgeform://reset-password?token=…`. The obvious
version of this feature is to share `forgeform://join-trainer?code=…`
directly. It would have been the smaller diff, and it would not have worked:

- **Messengers don't make custom schemes clickable.** WhatsApp, Signal and
  most email clients turn `https://` into a link and leave `forgeform://` as
  plain text. The trainer would be sending a code the client can't tap.
- **A custom scheme can't reach the store.** If the app isn't installed,
  `forgeform://` goes nowhere, silently. That is half of what was asked.

So the link is an ordinary web address, served by the one host ForgeForm
already has (the API on Cloud Run), and the page decides where to go. The
password reset already does the same thing for the same first reason
(`AuthController.ResetPasswordRedirect`), which is why this needed no new
infrastructure: no web host (none is chosen yet), no domain, no
`assetlinks.json`/`apple-app-site-association` files.

### A page, not a redirect

The reset flow answers with a 302 straight to `forgeform://`. That works there
because a password reset is only ever requested from inside the app, so the
app is installed. An invite goes to someone who may not have the app yet, and
a redirect to a scheme nobody handles shows an error page or nothing at all.
A page with a button can carry both outcomes.

### One button, two outcomes, on Android

On Android the button is an `intent:` URL:

```
intent://join-trainer?code=A3F2B891C7E4#Intent;scheme=forgeform;package=com.forgeform.app;S.browser_fallback_url=<Play Store URL>;end
```

Chrome resolves this itself: if an app with that package handles
`forgeform://join-trainer`, it opens; if not, Chrome navigates to the
fallback, the Play Store listing. That is exactly "opens the store or the
app", with no JavaScript and no guessing about whether the app is installed.
The page picks this form from the `User-Agent` on the server, which keeps the
page free of scripts (the API sends no `script-src`, and there was no reason
to need one).

Everywhere else the button is the plain `forgeform://` link. There is no App
Store button because there is no App Store listing to link to yet; the
controller says so in a `shortcut:` comment, and adding it is one line when
the listing exists.

## 3. Why the page reads nothing

`JoinLink` is `[AllowAnonymous]` and touches no database. It does not check
that the code exists, does not show the trainer's name, and answers every
well-formed code the same way.

That is deliberate. A page that said "Join Anna Becker" for a real code and
"Unknown code" for a made-up one would be an unauthenticated, un-rate-limited
oracle for guessing codes, and a way to learn who trains on ForgeForm. The
only place a code is checked is the redemption it was always checked at,
`POST api/TrainerClient/join/{code}`, which needs a signed-in account, a
recorded consent and passes the `invite` rate limiter. The link adds no new
way in.

The one thing the page does check is the code's *shape*
(`^[0-9A-F]{12}$`, after upper-casing), and anything else is a 404. The code
is written into the page's HTML and into a URL inside it, so it is a trust
boundary: without the check, `/join-link/<script>…` would be reflected
cross-site scripting on the API's own origin. Twelve hex characters cannot
carry markup, so nothing needs escaping once the shape holds.

## 4. Getting the code to the join screen

The app receives `forgeform://join-trainer?code=…` through `app_links`, in the
same `_MyAppState._handleDeepLink` that already handles the password reset.
The hard part is not receiving it but *when* it arrives:

- The client may be **signed in**, sitting on any tab.
- They may be **signed out**, because they just installed the app for this.
- They may be **mid-registration or in the profile questionnaire**, which a
  new client goes through after signing up.

Pushing the join screen the moment the link arrives works only in the first
case. Signed out, the router's redirect sends every route but `/` to `/`, so
a `/join-trainer?code=` route would drop the code at the door. And a screen
pushed onto the navigator during sign-in sits on top of the page that is
about to be replaced; when go_router swaps its pages after login, a pageless
route above the old page goes with it.

So the code waits. `_handleDeepLink` checks the shape and puts it in
`pendingInviteCode`, a `ValueNotifier` beside `JoinTrainerScreen`.
`HomeScreen`, the trainee app, listens to it and also reads it once after its
first frame. Whichever happens first, the home screen pushes
`JoinTrainerScreen(initialCode: code)` and clears the notifier, so it opens
once. `HomeScreen` is the right owner because it is the first screen that
exists only once all the gates are passed: `HealthConsentGate`,
`ProfileSetupGate` and `TrainerConsoleGate` all sit above it. A code that
arrives at a signed-in client opens at once; one that arrives before sign-up
opens when they first reach their home screen.

```
link tap ─▶ _handleDeepLink ─▶ pendingInviteCode = "A3F2…"
                                        │
           (sign in, consent, profile setup — however long it takes)
                                        │
                     HomeScreen mounted / listening
                                        ▼
                      push JoinTrainerScreen(initialCode)
```

### The link fills the code, never the consent

The join screen still asks for the sharing consent tick before it lets the
join through, exactly as when the code is typed. Joining a trainer shares
health data with them, and under Art. 9(2)(a) GDPR that consent has to be the
client's own explicit act (`docs/legal-compliance-eu-de.md` §17). A link that
joined on open, or pre-ticked the box, would turn a tap on a message into
consent. The widget test `an invite link fills the code in; consent is still
asked` pins this.

## 5. Why nothing failed before this existed

There was no bug here, only a missing step, which is exactly the kind of
thing no compiler or test reports: a client who gives up on typing a code
leaves no error behind. The two places this change can go wrong silently are
worth naming:

- **The page's two branches.** A desktop browser and an Android phone get
  different HTML. Testing the page by opening it on a laptop would only ever
  show the `forgeform://` form. `InviteLinkTests` asserts both, and that a
  malformed code is a 404 rather than a reflected string.
- **The hand-off.** A deep link that arrives at the wrong moment is dropped
  without a trace. The notifier is the guard; it is small enough that the
  test that matters is the one on the join screen it opens.

## 6. What it leaves out

- **No deferred deep link.** A client who installs from the store lands in a
  freshly installed app that doesn't know the code; the page tells them to
  open the link again. Passing the code through the Play install referrer
  would remove that tap, at the cost of a new dependency and an Android-only
  path. Worth it if trainers report clients getting stuck there.
- **No App Store button** until there is a listing.
- **Outstanding invites copy the code only.** The rows under "Outstanding
  invites" still copy the code. A trainer who closed the sheet can still send
  the code, and the page shows it, so this was left until someone asks.
- **Older app versions** receive `forgeform://join-trainer` and ignore it (the
  old handler only knew `reset-password`); the page still shows them the code.
- **A trainer's own phone.** The console never mounts `HomeScreen`, so a
  trainer who taps an invite link sees nothing until they open their own
  training. Redeeming their own code is refused anyway.

## 7. The general lesson

When a flow crosses an app boundary (a message, a browser, an install),
design for the moment the payload *arrives* separately from the moment it can
be *used*. The link reaches the app whenever the user taps it; the join screen
can only open once the user is signed in and through the gates. Holding the
value in one place and letting the first screen that can use it pick it up
handles every order those two can come in, where pushing on arrival handles
only the order you tested.

## 8. Off Android, the web app (added later)

The table in §1 had a row that did nothing useful: an iPhone without the app,
and a desktop, got the `forgeform://` button, and there is no App Store app for
an iPhone to have. Since the web app found a host (`app.forgeform.de`), the
page's button off Android opens it instead, at `/?invite=CODE`, and drops the
Play Store button and "open this link again", since nothing needs installing.
The web app reads the code from its own address in `_MyAppState.initState` and
puts it in `pendingInviteCode` through the same shape check as the deep link, so
§4 holds unchanged: the code waits for `HomeScreen`, and the consent is still
asked. The page's address for the web app is the first `Cors:AllowedOrigins`
entry, as for Stripe's return; with none configured the page keeps the old link.
`InviteLinkTests` covers the iPhone branch and that Android is unchanged. The
full story, including why the link must point at `/`, is in
`docs/iphone-web-app.md` §2.
