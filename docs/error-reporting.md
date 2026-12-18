# Error reporting: hearing about the errors users hit

Until December 2026, a Dart exception on a user's phone reached nobody. Flutter
doesn't usually crash on one: the screen goes grey in release (red in debug),
or a save silently does nothing, and the app carries on. The user saw it. We
didn't. This document explains how those errors now reach us, why they go to
our own API instead of a crash-reporting service, and what still doesn't get
reported.

## 1. Two kinds of crash

| What happens | Who can see it | Where to look |
| --- | --- | --- |
| The process dies: a native crash (libmpv, SQLCipher, a plugin's Kotlin/Swift) or an ANR | Only the OS. Dart is gone before it can say anything | Play Console → Android vitals → Crashes & ANRs. Free, already on |
| A Dart exception: uncaught in a widget, a callback, a `Future` nobody awaited, the background sync | Only the app | `client.error` lines in Cloud Run's logs (this document) |

Neither the compiler nor the test suite has anything to say about either. A
test fails on an exception it triggers. Uncaught errors on real devices come
from data and timing no test has.

## 2. Why our own API, and not Sentry or Crashlytics

Three reasons, each of which would have been enough on its own:

- **The web.** The console's CSP and `app-boot.spec.ts` refuse every host but
  the app's own origin and its API (`docs/legal-compliance-eu-de.md` §17), and
  that document says a crash reporter is optional processing that needs consent
  *before* it loads (§4). A report to our own API is neither a new host nor a
  new third party, so neither applies. Crashlytics wouldn't even run there.
- **Health data.** An exception's message can carry what was being parsed or
  saved: a food name, a weight. Sent to our own API, it stays on our own
  servers.
- **Nothing new to run.** Cloud Run already keeps our logs, and Logs Explorer
  can search them and alert on them.

What it costs: no grouping, no "affected users" count and no release
dashboard. If those start to matter, GlitchTip is a self-hosted server that
speaks Sentry's protocol and could run on the Dokploy server, with
`sentry_flutter` pointed at it. That is a second service to keep running, and
nothing so far has needed it.

## 3. The app side: `ErrorReporter`

`lib/core/services/error_reporter.dart`. `main()` calls `install()` right after
the binding, and so does the background sync isolate, because an isolate starts
with no handlers of its own. Two hooks cover everything uncaught:

- `FlutterError.onError` gets errors the framework catches: build, layout and
  paint errors, and gesture callbacks. It still calls `presentError`, so the
  console output is unchanged.
- `PlatformDispatcher.instance.onError` gets the rest, such as an unawaited
  `Future` that throws.

The background sync is a third case. Its error is awaited by Workmanager, which
swallows it, so the dispatcher's `try` now reports it and rethrows. Errors the
code catches on purpose (a failed row push, `SyncBusyException`) are handled
and are not reported.

Three decisions aren't obvious from the code:

- **Each distinct error once, at most 20 a run.** An exception in `build()`
  fires every frame. Without the de-duplication, one broken widget would be
  sixty requests a second. The key is the error's type plus the top frame of
  its stack.
- **Its own `Dio`, not `ApiClient`.** `ApiClient` refreshes a token on a 401 and
  retries, and logs and latches on failures. A report needs none of that, and
  a failing report must not create another report. It still takes
  `sharedHttpAdapter` for the pinned connection pool
  (`docs/mobile-data-usage.md` §10).
- **Best-effort.** A report that fails (offline, 429) is dropped and never
  queued. A queue would have to survive restarts. The next run reports the same
  error anyway if it happens again.

Debug builds send nothing, because the console already shows the error.

## 4. The API side: `POST api/client-errors`

`ClientErrorController` stores nothing. It writes one `LogError` line beginning
with `client.error`, with the platform, version, user id (or `anonymous`), type,
message, context and stack.

- **Anonymous**, because the app can fail before sign-in. A token sent with
  the report is still read, so a signed-in user's id is logged. An expired
  token doesn't refuse the report: `[AllowAnonymous]` never challenges.
- **Rate-limited per IP**, 30 a minute (`client-errors` in `Program.cs`). The
  per-user limit doesn't apply to anonymous callers, and the app itself sends
  far fewer.
- **One line per error.** Every field's line breaks become ` | `. Cloud Run
  turns each stdout line of the default console format into its own log entry,
  so a multi-line stack would be split across fifty entries. And a client that
  could send a line break could also write a fake `auth.*` line into our logs.
- **Lengths are capped** by the DTO's `[StringLength]`. The app cuts to the
  same limits first, because the API would refuse the whole report if one field
  were too long.

## 5. Reading them

In Cloud Run's Logs Explorer:

```
resource.type="cloud_run_revision"
textPayload:"client.error"
```

To be told instead of having to look, create a log-based alert on that filter
(Logs Explorer → Create alert), with an email notification channel.

## 6. What is still blind

- **Web stack traces are minified.** The release web bundle is dart2js output,
  so a frame reads `main.dart.js:1:23456` and a type may read `minified:Ab`.
  Reading them needs `flutter build web --source-maps` and the matching
  `.map` file. `shortcut:` not done, until a web report actually needs
  decoding.
- **Native crashes and ANRs** are in Play's Android vitals, not here (§1).
- **The API's own exceptions** go through the same simple console format, so
  their stack traces are split across log entries too. Fixing that (a JSON
  console that Cloud Logging reads `severity` from) is a separate change.
- **iOS** has no App Store build yet; once it does, Xcode Organizer's Crashes
  pane is the equivalent of Android vitals.

## 7. Privacy

A report is personal data: user id, device platform, and whatever an error's
message contains. The basis is legitimate interest (Art. 6(1)(f) GDPR: keeping
the app working). The privacy policy says so under "What we process" /
"Was wir verarbeiten" (`website/privacy.html`, `website/de/datenschutz.html`),
including that a message can carry part of what the user was typing. Its
legal-basis line ("fixing faults") and its retention line ("server logs: 30
days", Cloud Logging's default) already covered reports, so neither changed.
No new processor: it is the same Cloud Run and Cloud Logging that already hold
every request log. A change to what a report carries changes both pages.
