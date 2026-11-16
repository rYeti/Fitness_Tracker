# ForgeForm on an iPhone, through the browser

> **Note (2026-11-16):** `web_barcode_reader_test` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

ForgeForm has an Android app and a web app. The web app was built for trainers:
it is how the Trainer Console ships (`docs/web-hosting-dokploy.md`). It also
runs the whole trainee tracker for anyone who signs in without a licence
(`PostAuthHome`), which made it the only way an iPhone owner could use ForgeForm
while there is no App Store app. Three things stood between that fact and a
usable product: the barcode scanner refused to run in a browser, a trainer's
invite link led an iPhone nowhere, and the website spoke only to trainers.

This document explains each of the three, and what still doesn't work on an
iPhone in a browser, so nobody discovers it from a support message.

## 1. The scanner in a phone's browser

### What was there

`BarcodeScannerView.build` began with `if (kIsWeb || !isMobileDevice)` and showed
"Barcode scanning is only supported on mobile devices." Every browser, a phone's
included, got that message. The scan button on the Food tab stayed visible, so a
user on a phone tapped it and learned the scanner existed only to be refused.

The block had a reason, though it wasn't written down. `mobile_scanner` does
support the web, but its web implementation decodes barcodes with ZXing, and it
loads ZXing at the moment the camera starts, by injecting a script tag pointing
at `https://unpkg.com/@zxing/library@0.21.3`
(`mobile_scanner-7.0.1/lib/src/web/zxing/zxing_barcode_reader.dart:60`). Two
rules in this repository forbid exactly that:

- `web/index.html` carries `script-src 'self'`, so the browser refuses the
  script and the scanner fails to start (`docs/legal-compliance-eu-de.md` §17).
- Even without the policy, the request hands the visitor's IP address to a third
  party, which is what the policy exists to prevent (§4 of the same document).

So lifting `kIsWeb` alone would have produced a scanner that opens the camera
and never reads a code, with the reason visible only in a browser console on a
phone. Nothing in the test suite opens a camera, so nothing would have noticed.

### What it does now

The package lets an app choose where the script comes from:
`MobileScannerPlatform.instance.setBarcodeLibraryScriptUrl`, a no-op on every
platform but the web. The reader is now part of the web build:

| File | What it is |
|---|---|
| `web/zxing/zxing-library-0.21.3.min.js` | `@zxing/library` 0.21.3, `umd/index.min.js`, byte for byte, the file unpkg would have served (npm's `unpkg` entry for the package). Checked against npm's published sha512 (`hZHqFe2J…KXqrYgow==`) when it was added. It makes no network requests and has no source-map reference. |
| `web/zxing/LICENSE` | Its Apache 2.0 licence, which asks to travel with the file. The package's `package.json` says MIT; the licence file in the same package says Apache 2.0, and the file is what counts. |

`BarcodeScannerView.initState` points the package at it on the web
(`kWebBarcodeReader`), and the build's guard is now `if (!isMobileDevice)`
alone. In a browser Flutter sets `defaultTargetPlatform` from the user agent, so
a phone's browser counts as a phone and a desktop browser still gets the
message: a laptop's webcam is a poor barcode reader, and the message already
said "mobile devices".

Two smaller things the web needs. The torch button is hidden there, because
`mobile_scanner` throws `UnsupportedError` from `toggleTorch` on the web. And the
version in the file name matters: it is the version the package itself would
load, so the script's API is the one the package was written against. When
`mobile_scanner` is upgraded, compare its `scriptUrl` with ours.

`test/food/web_barcode_reader_test.dart` fails if `kWebBarcodeReader` stops
naming a file in `web/`, or becomes a full address that would load from another
host; with the file renamed it fails, with it present it passes. That is the
part a build can check. The camera itself can't be checked without a phone.

### What the scan sends where

The image never leaves the phone: ZXing decodes the frames in the page. The
decoded barcode is then looked up at Open Food Facts, from the app, exactly as
the Android app has always done (`FoodApi`), and the privacy review already
lists Open Food Facts as receiving the IP and the barcode. One difference: a
browser won't let a page set its own `User-Agent`, so the identifying agent
`FoodApi` sets is dropped and Open Food Facts sees the browser's. Whether Open
Food Facts answers a browser from another origin (CORS) could not be checked
from the session that built this, whose proxy refused the host; the first scan on
a phone answers it.

## 2. The invite link on an iPhone

`TrainerClientController.JoinLink` serves the page behind a trainer's invite
link (`docs/trainer-invite-links.md`). It had two branches: Android got an
`intent:` URL that opens the app or the Play Store, and everyone else got
`forgeform://join-trainer?code=…`. On an iPhone, with no ForgeForm app to
handle that scheme, the big button did nothing. The founder pack named this as
the trainer side's largest gap: every client with an iPhone was lost at the
first tap.

Off Android the button now opens the web app: `https://app.forgeform.de/?invite=CODE`,
labelled "Open ForgeForm in your browser", and the Play Store button and "open
this link again once it's installed" are left out, because nothing needs
installing. The address comes from the first entry of `Cors:AllowedOrigins`,
the same value Stripe's return uses (`TrainerLicenceService.WebOrigin`), so there
is one setting for "where the web app is". With nothing configured the page
falls back to the old `forgeform://` link. Desktops take the browser branch too:
a client opening the link on a laptop can now join there.

On the web app's side, `_MyAppState.initState` reads `Uri.base`'s `invite` query
parameter and hands it to `_holdInvite`, the same shape check and
`pendingInviteCode` the Android deep link already used. The rest is the existing
design, unchanged: the code waits until `HomeScreen` exists, past sign-in or
registration, the consent gate and the profile questionnaire, and the join
screen still asks for the sharing consent itself. The order is what makes it
safe: the web app uses path URLs (`usePathUrlStrategy`, `main.dart`), so go_router
does see `/?invite=…`, and its redirect sends a signed-out visitor on any other
path back to `/` with the query gone (`app_router.dart`, the `redirect`). The code
is read in `initState`, before the router is first built, and the link points at
`/`, which the redirect leaves alone. A link to any other path would lose it.

One shortcut, marked in the code: the query stays in the address bar, so
reloading the page offers the join screen again. A second join is refused by the
API, so it is untidy, not wrong; removing it needs `history.replaceState`, which
means a web-only import.

## 3. A page for people who train on their own

The website (`website/`) was written for trainers, in "Sie", with every button
leading to the console. It now has a second page, `/app` (`app.html`, German
`de/app.html`), for people who use ForgeForm themselves: what the free tier
holds, how to get it on Android (Google Play) and on an iPhone (Safari, then Add
to Home Screen), what doesn't work in a browser yet, and that a coach's invite
link brings their history along. It is in "du", like the app's own German
(73 "du" forms against 8 "Sie" in `intl_de.arb`). The landing pages link to it
from the hero ("Not a trainer? Get the app"), which phones see, and from the
desktop header ("The app").

That fourth header link overcrowded the desktop header: measured in Chromium,
"How it works" and "The app" broke onto two lines at 900 px, and the German row
ran past the page edge at 900 px and still wrapped at 1024 px. The section links
now appear from 1200 px (below that the header keeps the logo, the language
switch, Sign in and the button), and they never wrap. All four pages were
measured at 360, 899, 900, 1024, 1199, 1200, 1280 and 1440 px: no wrapped link,
no horizontal scroll, the header inside its 16 px margins, and every link on the
new pages answering 200 through the site's real `nginx.conf`.

## 4. What an iPhone in a browser still can't do

| Topic | Why | What the page says |
|---|---|---|
| Buying Pro | Until `docs/web-pro-billing.md` goes live, Pro is sold through Google Play only; the web app has no store and no web billing (`docs/legal-compliance-eu-de.md` covers what web billing would add: withdrawal right, VAT) | Pro comes from the Android app, or from a trainer's plan |
| Notifications | The app's reminders and rest-timer alerts are local notifications, which don't exist on the web; iPhone web push needs Home Screen install *and* a web push implementation the app doesn't have | Keep ForgeForm open while resting |
| Staying signed in | Safari clears a site's storage after 7 days without a visit unless it is on the Home Screen. Logged data is on the server, so the cost is a sign-in | Add it to the Home Screen |
| First load | The web build downloads several megabytes before it starts; cached afterwards | Nothing |

The Play Store link on the page and on the invite page works once the listing
is public; releases still go to the internal track.

## 5. The lesson

All three gaps were absences, and an absence makes no error. A guard like
`kIsWeb` reads as "not supported" and stays true long after the reason behind it
has a fix, because nobody wrote the reason down; the reason here was a CDN, not
the camera. An invite button that does nothing on one kind of phone fails only
in the hand of someone the trainer never hears from again. When a platform
check refuses a feature, write next to it what it is protecting against, so the
next person can tell whether that is still true.
