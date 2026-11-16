# End-to-end tests for the web bundle: how they work and why

> **Note (2026-11-16):** `audit.spec.ts`, `test-phone-findings.spec.ts`, `text-wrap.spec.ts`, `seed-review-data.mjs` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

A walkthrough of the Playwright suite in `e2e/`, written to be read on its own.
It covers why the web target is the one that needed E2E, the single fact about
Flutter web that determines how every test in this repo must be written, and
the defect the first green run turned up — one that had been in the shipped
bundle the whole time without a build or a test ever noticing.

Line references are to the commit that introduced this document.

---

## 1. The target that had no tests was the one that ships to strangers

`fittnes_tracker/test/` holds Flutter widget and unit tests, and
`FitTracker.Api.Tests/` holds backend tests. Both run in CI. Neither runs the
application.

For the trainee app that gap is tolerable — an Android build is exercised by
hand before a release goes to the internal track, and `docs/android-release.md`
describes a pipeline that assumes a human looks at the result. The Trainer
Console is different. Per CLAUDE.md, *the browser is the trainer's workstation*:
the console is delivered as a Flutter web bundle, `.github/workflows/web.yml`
builds and uploads that bundle on every push, and nothing between `flutter build
web` and a trainer's browser ever loaded the thing.

`flutter build web` succeeding proves that Dart compiled. It proves nothing at
all about whether the resulting bundle starts. Section 4 is what that gap was
hiding.

---

## 2. The whole app is a `<canvas>`, and that decides everything else

This is the fact that shapes the entire suite, so it goes first.

Flutter web does not render widgets to HTML. Since the HTML renderer was
removed, there is exactly one output: CanvasKit paints every pixel — text,
buttons, icons, the lot — into a canvas surface. Open the built app and read
`document.body`:

```html
<flutter-view flt-view-id="0">
  <flt-glass-pane></flt-glass-pane>
  <flt-text-editing-host></flt-text-editing-host>
  <flt-semantics-host></flt-semantics-host>
</flutter-view>
```

That is the app. All of it. There is no `<button>`, no heading, no text node.
`page.getByText('Login')` matches nothing, not because the button is missing but
because the word "Login" is a shape drawn on a bitmap. Every habit carried over
from testing a DOM application — CSS selectors, test ids, text matching —
is simply unavailable.

Nor is `<canvas>` itself a useful anchor. `page.locator('flutter-view canvas')`
returns **zero** on a fully painted app; the engine keeps its rendering surface
out of reach of a document query. `waitForFlutterBoot`
(`e2e/fixtures/flutter.ts:48`) waits on `<flutter-view>` and the semantics
placeholder instead, which is the earliest pair that reliably means the engine
came up. An earlier draft waited on a canvas and hung for the full 60-second
timeout against an app that was, visibly, working.

### The one seam: the accessibility tree

Flutter mirrors its `Semantics` tree into real DOM elements — but only when
accessibility is switched on, because building it costs memory and frame time.
Once on, the login screen materialises:

```html
<flt-semantics role="group">
  <flt-semantics role="img"></flt-semantics>
  <flt-semantics><span>ForgeForm</span></flt-semantics>
  <flt-semantics><span>Welcome back</span></flt-semantics>
  <flt-semantics><input aria-label="Username" type="text" inputmode="email"></flt-semantics>
  <flt-semantics><input aria-label="Password" type="password">
    <flt-semantics role="button" tabindex="0"></flt-semantics>
  </flt-semantics>
  <flt-semantics role="button">Forgot password?</flt-semantics>
  <flt-semantics role="button">Login</flt-semantics>
  <flt-semantics><span>Don't have an account?</span></flt-semantics>
  <flt-semantics role="button">Register</flt-semantics>
</flt-semantics>
```

Roles and accessible names, and nothing else. So every assertion in this suite
is `getByRole` / `getByLabel` / `getByText` against that tree — not as a style
preference, but because it is the only surface that exists.

The consequence worth internalising: **CLAUDE.md's accessibility rules are now
load-bearing.** "Every interactive element needs a semantic label for screen
readers" reads like a courtesy until you notice that an unlabelled widget is
also untestable. A screen built without `Semantics` is a screen this suite
cannot see.

### Turning it on

Flutter exposes the switch as a hidden button:

```html
<flt-semantics-placeholder role="button" aria-label="Enable accessibility"
  style="position: absolute; left: -1px; top: -1px; width: 1px; height: 1px;">
```

`enableFlutterSemantics` (`e2e/fixtures/flutter.ts:22`) clicks it —
via `el.evaluate(e => e.click())`, not Playwright's `.click()`. Playwright's
actionability checks would refuse a 1×1 element parked off-screen, and rightly
so; dispatching the event directly is the correct move for an element
deliberately hidden from sighted users, not a workaround.

The rejected alternative was to call `SemanticsBinding.instance.ensureSemantics()`
from `main()` behind a `--dart-define`. It is more deterministic and does not
depend on an element name Flutter could rename. It was dropped because it costs
a second CI build — the tested bundle would no longer be the uploaded bundle —
and because touching `main.dart` to make tests pass is how a test suite starts
diverging from the thing it tests. Clicking the placeholder means the suite runs
against the exact artifact `web.yml` hands to a host.

---

## 3. `input[type="password"]` has no role at all

A small trap, recorded because it costs twenty minutes each time.

The username field is `<input type="text" aria-label="Username">`, so
`getByRole('textbox', { name: 'Username' })` works. The password field looks
identical in the markup and does not work: `<input type="password">` has **no
implicit ARIA role**, by specification. It is not a `textbox`. It is nothing.

`getByLabel('Password')` (`e2e/tests/app-boot.spec.ts:21`) is the handle. The
accessible name is the only thing an obscured field exposes.

---

## 4. The bundle could not boot without Google's CDN, and nothing caught it

The first real run failed on every test with the app never mounting. The
browser console:

```
[reqfail] https://www.gstatic.com/flutter-canvaskit/…/canvaskit.wasm
          net::ERR_TUNNEL_CONNECTION_FAILED
[pageerror] Error: TypeError: Failed to fetch dynamically imported module:
          https://www.gstatic.com/flutter-canvaskit/…/canvaskit.js
```

By default `flutter build web` emits a bootstrap that fetches the CanvasKit
engine from `gstatic.com` **at runtime**. The `canvaskit/` directory sitting in
`build/web` is not used. So the artifact `web.yml` has been uploading all along
— the one described as "a complete static bundle — point Netlify, Firebase
Hosting, a GCS bucket, or Cloud Run at it" — is not complete and does not run
without a live third-party CDN.

`flutter build web --release --no-web-resources-cdn`
(`.github/workflows/web.yml:37`) bundles the engine into the output instead.

### Why nothing caught it

Every check the repo had asks a question one layer below the failure.
`flutter analyze` reads source. `flutter test` runs widgets in a Dart VM with no
bootstrap, no browser and no network. `flutter build web` produces files and
exits zero — the fetch it configures is a URL in a JavaScript file, and no
compiler validates a URL. The bundle had never been loaded by a browser inside
CI, so the first moment anything could have noticed was the first moment
something did.

This is the recurring shape in this repo's `docs/`, in a new costume: **the
artifact is not the thing.** `docs/trainer-session-review.md` records rows read
as the present when they were a point-in-time record;
`docs/sync-account-switch-duplication.md` records a pull that could not see
drift because it skipped what it already had. Here, a build that succeeds is
read as an app that runs. In each case the mistake is trusting a proxy for the
property you actually care about, and in each case the type system is content
because the proxy is well-typed.

The general rule: *if a pipeline's output is meant to be executed, the pipeline
must execute it.* Producing bytes is not evidence.

### What this changes about deployment

The uploaded artifact is now self-contained: larger by the CanvasKit payload,
cacheable, and with no runtime dependency on a Google domain. For a trainer
console — a tool people use at work, sometimes behind a corporate proxy that
does not have `gstatic.com` on an allowlist — that is the behaviour you want
regardless of testing. If the size ever matters more than the independence,
reverting is one flag; the E2E job would then need its own build, and the
comment at `.github/workflows/web.yml:33` says so.

---

## 5. The static server is hand-written on purpose

`e2e/tools/serve-web.mjs` is about seventy lines where `npx serve --single`
would have been a dependency and a flag.

The reason is that one rule in this repo's hosting contract is stated in prose
in three places and enforced nowhere: *whatever host serves this bundle must
rewrite unknown paths to `/index.html`, or a refresh on a deep link 404s.*
Prose does not fail. Writing the server means the rule is executable, and
`tests/app-boot.spec.ts:56` exercises it — `/trainer/clients/42` must return 200
and mount the app.

The paired test at `:65` matters as much: a missing asset must still 404. A
rewrite implemented as "serve index.html for anything not found" turns a typo'd
font URL into a 200 response containing HTML, and the failure then surfaces
somewhere unrecognisably far from its cause. `serve-web.mjs:77` only falls back
for paths with no file extension.

The server also sets `Cross-Origin-Opener-Policy` and
`Cross-Origin-Embedder-Policy`, which the engine expects when fetching its wasm
modules. A host that omits them will fail in ways this suite would not have
predicted — worth checking against whichever host is eventually chosen.

---

## 6. What the suite deliberately does not do

Per YAGNI, the current suite has no authentication, no backend, no fixtures, no
page objects and no test database. It boots the bundle and asserts on the
signed-out screen. Ten tests, about eighteen seconds.

Two of those tests earn their place beyond smoke coverage:

| Test | The rule it pins |
| --- | --- |
| `sends a signed-out visitor to login, not the welcome screen` | CLAUDE.md, "Web support": pre-auth collects nothing — `WelcomeScreen` on mobile, straight to login on web. The check in `main.dart:474` is `kIsWeb`, a *platform* test, so it must hold at 390px as well; both Playwright projects run it. |
| `boots without throwing` | Distinguishes real exceptions from the one known-benign refusal (`purchases_flutter`'s CDN script, blocked by the page's Content-Security-Policy), so a genuinely new one is visible rather than lost in noise. |
| `contacts no host but its own origin and its API while booting` | The legal rule in `docs/legal-compliance-eu-de.md` §4 and §17.1: no request leaves for a third party before the visitor has consented to anything. Records every request origin; a request the page's CSP refused never left, so it is not counted. A new legitimate backend goes in `API_ORIGINS`, in review. |

`purchases_flutter`'s script is refused by the CSP in `web/index.html` and its
refusal is logged; `app-boot.spec.ts` filters that line by name rather than by
loosening the assertion, so if it ever starts failing differently the test still
speaks up. See `docs/legal-compliance-eu-de.md` §17.1 for why it is blocked rather
than merely tolerated.

The natural next step, when the console has screens worth driving, is a signed-in
fixture. That needs a decision this change does not make: a seeded test account
against a running API, or an intercepted network layer. Both are real work and
neither is needed to assert that the app starts.

---

## 7. Working with the agents

`playwright init-agents` installed three subagents at
`.claude/agents/playwright-test-{planner,generator,healer}.md`, wired to the
`playwright-test` MCP server declared in the repo root `.mcp.json` and pointed
at `--config e2e`.

The planner explores a running app and writes a test plan; the generator turns a
plan into a spec while driving a live browser; the healer debugs failures. They
copy `e2e/tests/seed.spec.ts` as the template for new specs, which is why that
file exists and why `playwright.config.ts:9` excludes it from runs — it is a
template, not a test.

One caveat carries over from section 2: these agents were written for DOM
applications and will reach for CSS selectors and text matching by default.
Against this app that produces specs that find nothing. Point them at
`e2e/fixtures/flutter.ts` and the `appPage` fixture, and review generated
locators for role-and-name form before keeping them.

---

## 8. The short version

- Flutter web is a canvas. Roles and accessible names are the only queryable
  surface, so accessibility work is test infrastructure.
- `<input type="password">` has no ARIA role. Use the label.
- Build with `--no-web-resources-cdn` or the app fetches its engine from
  `gstatic.com` and dies without it.
- A build that succeeds is not an app that runs. If CI produces something meant
  to be executed, make CI execute it.

---

## The signed-in fixture, and which way the open question went

§6 left a decision open:

> The natural next step, when the console has screens worth driving, is a
> signed-in fixture. That needs a decision this change does not make: a seeded
> test account against a running API, or an intercepted network layer. Both are
> real work and neither is needed to assert that the app starts.

It went to **a real API**. The reason is not purity. The findings that needed
this were contrast off rendered pixels and the accessibility tree of a
*populated* list, and an intercepted network layer can only ever hand back the
shapes you already mocked — it would have shown a food list of exactly the
length I chose, with exactly the labels I invented.

Sign-in goes through the real login screen rather than a planted token for the
same reason. Signing in is what runs `PostAuthHome`'s console-or-trainee
decision, `ProfileSetupGate`, and the `SyncService.pullAll()` that fills the
local drift database every trainee screen reads from. A planted token skips all
three and lands you on screens that are empty for the wrong reason.

`tools/seed-review-data.mjs` writes its data through the app's own endpoints
rather than as SQL, so it cannot drift from the schema.

### Four things this needed that were not obvious

**Typing drops characters.** Flutter routes keys through a hidden input it
repositions and re-creates as focus moves. In a password field this is not
cosmetic: a dropped character and a wrong password both surface as a 401, so a
flaky login is indistinguishable from a broken one. `typeReliably` types, reads
the value back, and retypes.

**`waitFor({ state: 'detached' })` resolves immediately when the locator matches
nothing.** The first fixture waited for the login button to disappear and
"succeeded" in 200ms without ever signing in. Every screenshot underneath was
of the login screen, and the suite was green. It now asserts the button exists
*before* waiting for it to go, and confirms a nav afterwards.

**Profile setup is part of the sign-in path.** Completion is stored per account
in local prefs, so a fresh browser profile always sees the questionnaire
however many times that account has signed in elsewhere.

**No single name works at both widths.** The console's first section is
"Dashboard" in the desktop sidebar and "Home" in the narrow bottom bar
(`consoleNavDashboardShort`). `navDestination()` tries `role=tab` then
`role=button`, because Material 3's `NavigationBar` emits a tablist and the
sidebar is a column of buttons.

### Pointing a build at the local API

`serverUrlDefault` is a `String.fromEnvironment('FORGE_API_URL', ...)`:

```
flutter build web --release --no-web-resources-cdn \
  --dart-define=FORGE_API_URL=http://127.0.0.1:5080/
```

It used to be a plain const, and the way to review against localhost was to
edit the line and remember to revert it — a production URL one forgotten
`git checkout` away from being wrong, re-verified by hand every time. The
default is unchanged and is what every shipped build uses.

### The 800px project

`Breakpoints.isDesktop` is `> 1024`, so everything from 600 to 1024 gets the
phone layout. The suite had only 1440 and 390 and could not see that band at
all. It is now its own project. The stale comment on the 390 project — which
said the console collapses below 600px — is corrected.

### The audit sweep

`AUDIT=1 npx playwright test audit.spec.ts` walks both surfaces at all three
widths and writes an accessibility tree, a screenshot and a summary table per
screen to `audit-out/`. It is skipped without `AUDIT=1`, because it needs a
seeded API behind it and the rest of the suite deliberately does not.

Its output is evidence, not a pass/fail gate. Three of its own metrics were
wrong before they were right — see `docs/frontend-design-review.md` §12a — so
treat a number it produces the way you would treat a number from any other
untested program: change the thing it measures, and check that the number
moves.

### The text-wrap sweep

`WRAP_CHECK=1 npx playwright test text-wrap.spec.ts` needs a build made with
`--dart-define=FORGE_TEXT_WRAP_PROBE=true` and explores the app by tapping
rather than by a list of screens. Its setup also fixed `waitForSync`, which had
been timing out silently on every audit because the web build never synced.
See `docs/text-wrap-check.md`.
---

## Checking the test-phone findings, in German

`tests/test-phone-findings.spec.ts` checks the six fixes from
`docs/test-phone-findings-2026-10.md` against the seeded API, a seventh
check that a browser sign-in syncs at all, and two more for what the
browser run turned up besides (§8). Run it with
`AUDIT=1 npx playwright test test-phone-findings.spec.ts --workers=1`.

**It runs with a German browser** (`test.use({ locale: 'de-DE' })`). Four
of the six findings were German-only, and the app follows the browser's
language. The fixture's `signIn` knows only the English labels, so the spec
signs in with its own helper that accepts both (Anmelden/Login,
Benutzername/Username, Passwort/Password, Später einrichten/Set up later).

**One worker, and a wait on 429.** The API allows five logins a minute per
IP (the `auth` rate limiter), and every test signs in. With parallel
workers, the third test's login is refused. The spec's sign-in waits out a
429 and tries again, and `--workers=1` keeps the logins one at a time. Each
test gets four minutes for the same reason.

**Colour is read from pixels.** Check 3 clips a screenshot to a button's
semantics rectangle and takes the most common colour, which for a filled
button is its fill. It measured rgb(178, 75, 43), exactly
`forgeOrangeFill`, for both "Training starten" and the FAB.

**The dark theme has to arrive by itself.** The seed asks for
`themeMode: 'dark'`. An earlier version of check 3 flipped the Profile tab's
switch, because a fresh browser lost the server's dark on its first sign-in.
That workaround hid a real bug: the settings pull skipped the theme, and its
own write woke a push that sent the default `light` back to the server
(§8.1 of the findings doc). With settings given a sync status, the switch
must already read "Dunkelmodus" after the first pull, and the check asks the
API afterwards that it still holds dark and 2,900 kcal. A workaround in a
test is a finding nobody has filed yet.

**Checks 6, 8 and 9 cover the follow-ups in §8.** Check 6 types reps right
before "Nächster Satz" and polls `GET api/ScheduledWorkout` until set 1
reads 82.5 kg × 8. Check 8 measures the Gym tab's day buttons and "Übung
bearbeiten". Check 9 reads the dashboard and the Food tab for German numbers
and meal names.

**The first check that needed synced data found that a browser never
synced.** That is check 7, and §7 of the findings doc. Until the lease fix,
every trainee screen in this suite was showing an empty local database,
which also means anything earlier audits concluded about populated trainee
screens on the web was measured on a database that had never been filled.

