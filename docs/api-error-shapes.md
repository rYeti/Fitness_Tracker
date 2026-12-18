# Consistent error response shapes (issue #19)

> **Note (2026-11-16):** `ApiErrorShapeTests` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.
>
> **Note (2026-12-18):** §9 finishes the issue: the text refusals that §6 kept as text now answer the shape too. A new `ApiErrorShapeTests` holds one test, for that rule. The other test names in §4–§7 are still the removed ones.

Issue #19 was filed in March 2026, before most of the API existed. It asked that every
error look like `{ "status": 400, "message": "...", "errors": [] }`, that validation
errors fill `errors` field by field, that an unhandled exception answer a generic 500 with
no stack trace, and that a 404 look like every other error.

By November the API had over a hundred error answers, and two clients that read them: the
shipped Android builds and the deployed Trainer Console. A phone that can't read the answer
to a sync write can stop syncing (`docs/mobile-data-usage.md`). So the issue was done in a
narrower form than it was written. Every error gets the three fields **added beside** what
it already carries. Nothing a client reads changes type or goes away.

The code is `FitTracker.Api/ApiErrorShape.cs` (about 80 lines), wired in `Program.cs` by
`AddApiErrorShapes()` and `UseApiErrorShapes(app.Environment)`. The tests are
`FitTracker.Api.Tests/ApiErrorShapeTests.cs`.

## 1. What the clients read, and so what must not change

Before changing anything, every place in the Flutter code that reads an error body was
listed (`grep` for `response?.data`, `['error']`, `['message']`, `['errors']`,
`DioException`, `apiErrorCode`):

| Reader | What it reads | From which answers |
|---|---|---|
| `apiErrorCode` (`lib/core/network/api_error.dart`), used by auth, email change, account deletion (`subscription_not_cancelled`), exercise demos, food tracking, `not_a_trainer` | `error`, only when it is a **string** in a **map** | every coded refusal |
| `classifyAuthError` | `error` (`too_young`, `health_consent_required`, `unknown_account_type`), then the status code | auth |
| `CheckInApi.submit` | `error == 'questions_changed'` on 409; 400/404 by status alone | check-ins |
| `TrainerLicenceRepository._asInviteException` | `error`, `message` (as `String?`, diagnostics only), `seatsUsed`, `seatLimit` (as `int?`) | invites, join |
| `TrainerConsoleRepository._unknownExerciseOr` | whether a 400's body **has the key** `unknownExerciseIds` | programme/workout saves |
| `SyncService._refusedId`, `_goneId`, `_goneIds` | `id` (`String?`) on 409; `id` and `ids` (list) on 410 | every create (`ClientIds`) |
| `ApiClient._isTokenRejection` | the `WWW-Authenticate: Bearer` **header** of a 401, never the body | every request |
| `ChatKeyApi.fetchPeer`, `AccessProvider.webPurchaseLink` | the 404 **status** ("no key", "the web sells nothing") | chat keys, web billing |

Nothing reads `errors`, `title`, `detail` or `status` from an error body. The Playwright
suite reads only success bodies.

So the rules were: never add a key a client tests for the presence of
(`unknownExerciseIds`, `error`, `id`), never overwrite a key that is already there
(`message` exists on several bodies, as a string), keep `id`/`ids`/`seatsUsed`/`seatLimit`
as they were, never change a status code, and leave the 401 header alone.

## 2. Why ASP.NET's machinery and not a middleware of our own

A hand-written middleware would have to buffer every response body to change an error.
That means reading the response stream back, parsing it and writing it again. It would sit
in the path of every success too, and it would have to tell an HTML page from JSON by
sniffing. ASP.NET already has a hook for each kind of error, and each hook sees the error
before it is written:

| Error | Where it comes from | Hook used |
|---|---|---|
| `NotFound()`, `Unauthorized()`, `StatusCode(500)` with no body | MVC's client-error mapping (`[ApiController]`) turns these into `ProblemDetails`, as it already did | `CustomizeProblemDetails` |
| Model validation 400 | `InvalidModelStateResponseFactory` (still wrapped by `ValidationFailureLogging`) → `ValidationProblemDetails` | `CustomizeProblemDetails` |
| Unknown route 404, 405, the rate limiter's 429, the JWT challenge 401, `Forbid()` 403 | responses with no body at all | `UseStatusCodePages()`, which writes `ProblemDetails` |
| Unhandled exception | nothing caught it | `UseExceptionHandler()`, which writes `ProblemDetails` |
| `BadRequest(new { error = … })` and the like | a controller or filter's own object | `ErrorBodyFilter`, a global `IAlwaysRunResultFilter` |
| `NotFound("Workout not found")` and the other text refusals | a controller's own string | `ErrorBodyFilter` (since §9) |

`CustomizeProblemDetails` runs for every `ProblemDetails` ASP.NET makes: MVC's
`DefaultProblemDetailsFactory` applies it, and so do status code pages and the exception
handler. It adds `message` (the problem's `detail`, else its `title`, else the status's
reason phrase) and an empty `errors`. The status is already there.

`ErrorBodyFilter` is the one piece of our own. It covers about fifty coded bodies across
the controllers and the `ClientIds`, `BatchLimit` and licence filters. For an
`ObjectResult` of 400 or more whose value is neither a string (§9 covers those) nor a `ProblemDetails`, it
serialises the value with MVC's own JSON options, so the property names come out exactly
as they would have been written. If the result is a JSON object, it adds `status`,
`message` (the reason phrase) and `errors` with `TryAdd`, which never replaces a key that
is already there. A body that already has a `message`, such as `seat_limit_reached` or
`licence_lapsed`, keeps its own.

It is an *always-run* result filter because the 409 and 410 come from exception filters
(`ClientIdConflictFilter`, `ClientIdGoneFilter`) and the batch 400 from an action filter.
An ordinary result filter skips results made by an exception filter. It runs after MVC's
client-error filter (order −2000), so a bodiless result has already become a
`ProblemDetails` by the time it sees it, and it leaves that alone.

The rejected alternative was editing every controller to return one error DTO. That means
over a hundred edits, each a chance to drop a field a shipped app reads, and no single
place a test could pin.

## 3. `errors` is an object, not the issue's array

The issue drew `errors: []`. The validation 400 has always answered
`errors: { "Name": ["The Name field is required."] }`, which is ASP.NET's
`ValidationProblemDetails`. Turning that into an array would change the type of a field
that already exists, which is the one thing this change must not do. Nothing in the app
reads `errors` today. But "nothing reads it" was also true of many fields before a client
started reading them. The map is also field-level detail, keyed by the field.

So `errors` is the same type everywhere: an object of field → messages, and `{}` when
validation didn't fail. A validation problem's own `Errors` property already writes
`errors`, so `CustomizeProblemDetails` adds the empty one only to other problems.
Otherwise the JSON would carry the key twice.

## 4. The 500, and the 413 it nearly swallowed

Before this change, an unhandled exception reached Kestrel, which answered 500 with an
empty body and logged the exception. Now, outside Development, `UseExceptionHandler()`
answers:

```json
{ "type": "…", "title": "An error occurred while processing your request.",
  "status": 500, "traceId": "…", "message": "An error occurred while processing your request.",
  "errors": {} }
```

The exception's message and stack never appear in the body. The handler still logs the
exception, as Kestrel did. So the log is no worse than before, and the PII rule of
`docs/security-low-findings-auth.md` §6 still applies to what we choose to log ourselves.
Development keeps ASP.NET's own exception page. The handler is installed only outside
Development, as in the ASP.NET template.

Neither the compiler nor any existing test would have noticed one regression this
introduced. Kestrel turns a body over `RequestLimits.MaxBodyBytes` into a
`BadHttpRequestException` carrying 413, and Kestrel itself answered that 413. An exception
handler placed in front of it catches the exception first and, by default, answers 500.
The app would then retry a "server error" that is really "this will never fit". The
handler's `StatusCodeSelector` keeps a `BadHttpRequestException`'s own status, and
`SuppressDiagnosticsCallback` keeps the client's bad request out of the error log, where
Kestrel had never put it. `A_request_Kestrel_refuses_keeps_its_own_status_rather_than_becoming_a_500`
pins this.

Every exception mapping that existed is untouched, because each one catches before the
handler sees anything. `ClientIds`' 409/410 come from MVC exception filters.
`SubscriptionNotCancelledException` → 503 is caught in `AuthController.DeleteAccount`.
Every other `catch` is in a controller or service. The handler only sees what nobody caught.

The pipeline position is right after `UseSecurityHeaders()`. Those headers are written in
`OnStarting`, and the exception handler's `Response.Clear()` doesn't remove `OnStarting`
callbacks, so a handled 500 keeps them. CORS also applies its headers on starting.

## 5. 401: the header is the verdict, and stays the only one

`docs/auth-session-expiry.md` rests on one distinction. JwtBearer's challenge carries
`WWW-Authenticate: Bearer` and means "this session is over". A controller's bare
`Unauthorized()` carries no header and means "not this". Status code pages now give the
challenge a body. A bare `Unauthorized()` already had one, a `ProblemDetails` from MVC.
The two bodies are the same shape with the same title, and neither carries an `error`
code. So the body says nothing about the session either way, and the header is still the
only signal. `Only_the_Bearer_challenge_carries_WWW_Authenticate` pins both halves.

## 6. What keeps its old shape, and why

**Text bodies (until §9).** `NotFound("Workout not found")`, `BadRequest("Password is incorrect.")`,
`Unauthorized("Invalid username or password.")`, `Conflict("This workout has logged
history…")` and the rest are written by MVC's string formatter as `text/plain`, not JSON.
Dio hands them to the app as a `String`. An object in their place would change their type,
and `ErrorBodyFilter` skips strings for that reason. There are about 55 of them, in
`WorkoutController`, `WorkoutPlanController`, `ScheduledWorkoutController`,
`WeightTrackingController`, `ExerciseController`, `TrainerClientController`,
`TrainerConsoleController`, `DeviceTokenController`, `ChatKeyController` and
`AuthController` (find them with
`grep -rE '(NotFound|BadRequest|Conflict|Unauthorized)\("' FitTracker.Api/Controllers`).
`A_string_body_stays_plain_text` pinned this. §9 reverses it. The reason given here was
that an object would change the body's type for a client that reads a `String`. No such
reader exists, and §9 records the search that showed it.

**A JSON array or scalar error body.** None exists today. The filter adds fields only to
an object.

**HTML pages.** The reset, confirm-email, invite and cancellation pages are
`ContentResult`s with a body. The filter only touches `ObjectResult`s, and status code
pages only fill an empty response, so neither changes them. `CancellationController` is the
one non-`[ApiController]` endpoint, and a browser posts its form. Its bare
`StatusCode(415)` and the "cancellation" policy's 429 had no body. Status code pages would
have made them JSON. `[SkipStatusCodePages]` on the controller keeps them as they were
(`The_cancellation_page_answers_HTML_and_its_bodiless_415_stays_bodiless`).

**SignalR.** A `HubException` travels on the hub protocol, never through MVC. The hub's
negotiate 401 gains a body like any other challenge, and the SignalR client reads only the
status.

**Success responses.** The filter acts only on 400 and above, and status code pages only
on empty error responses (`A_success_is_unchanged`).

## 7. Why the tests had nothing to say, and what now does

Every existing controller test calls an action method directly. That runs no filter, no
status code page and no exception handler. So an API with no error shaping at all, or one
whose shaping dropped `unknownExerciseIds`, passed all 924 of them. The new tests build a
real pipeline on `TestServer`, in `Program.cs`'s order, with the API's own exception and
action filters and its `CancellationController`. They cover one test per acceptance
criterion, three real coded paths (`id_deleted` with `ids`, `id_in_use`,
`batch_too_large`, plus the `unknownExerciseIds` 400 and a body with its own `message`),
the 401 header, the 429, success and the HTML page. On the Flutter side,
`api_error_test.dart` reads a code from a body carrying the new fields. The existing
client tests for 409/410, check-ins, auth and programme saves still pass unchanged.

## 8. The lesson

An error body is an API the moment a client branches on it. Fields added beside the old
ones are free. A field that changes type, or a key that suddenly exists, is a breaking
change, even when the issue asking for it predates the client. Before reshaping an answer,
list who reads it. Add to the answer, never replace in it. Then check what the new layer
catches that something further down used to answer differently: here, Kestrel's 413.

## 9. The text refusals get the shape too (December 2026)

§6 left about fifty-five refusals as plain text: `NotFound("Workout not found")`,
`BadRequest("Password is incorrect.")`, `Unauthorized("Invalid username or password.")`,
`Conflict("This workout has logged history and can't be deleted.")` and the rest. So the API
still had two kinds of error, and the issue's "every error has one shape" was not true. They
now answer the same shape as everything else:

```json
{ "status": 404, "message": "Workout not found", "errors": {} }
```

The change is in `ErrorBodyFilter`, not in the controllers. When the value of an error
`ObjectResult` is a string, the filter builds the body from it. The string becomes `message`,
because it is the one human-readable thing the refusal has, and the reason phrase is used only
when a body has nothing better. `status` and an empty `errors` are added as for every coded
body. No call site changed, so no wording and no status code changed.

### Why §6's reason didn't hold

§6 kept text as text because an object in its place "would change its type". That is a claim
about readers: it matters only if some client reads the body as a `String`. So the readers were
listed again, this time in **every build that shipped**, not only in today's code. A phone can
run any of them, and none can be updated. The 34 `play/*` tags (`play/1.0.2+12` to
`play/1.0.2+46`) were each searched for every way of reading an error body: `response?.data`,
`data is String`, `data as String`, `data.toString()`, `['message']`, `contains(` on any
refusal's wording, `ResponseType.plain` and `validateStatus`. The web console is deployed from
`main`, so today's `lib/` is the only console build there is.

| What a build does with an error body | Where | What a text refusal turned into an object does to it |
|---|---|---|
| Reads a key only after `data is Map` (`apiErrorCode`, `classifyAuthError`, the licence repository, check-ins, the sync's `id`/`ids`) | every build | A `String` and an object without that key give the same `null` and the same fallback. The new body carries no `error`, `id` or `ids` |
| Tests whether a 400 has the key `unknownExerciseIds` | console | The new body never has it |
| Logs it (`api_client.dart`) | every build | A map is logged instead of a string |
| Matches a refusal's wording, asks Dio for plain text, or lets an error status through `validateStatus` | none | Nothing to break |
| Shows a map body's `message` in a snackbar, else a localised generic message (`_toggleMyPin`, `PUT api/TrainerClient/my-nutrient-pins`) | `+23` to `+32` only | See below |

The last row is the one reader that notices the change, and only today's code was searched in
§1, so it was missed there. It had already left `lib/` by the time anyone looked. The endpoint has one text refusal,
`BadRequest("Unrecognised nutrient key.")`. On those builds that 400 used to show the generic
"couldn't save" message. It now shows the English sentence. This was accepted for three
reasons. First, the 400 needs the app to send a nutrient key the server doesn't know, and the
server's catalogue only ever gains keys. Second, those builds already show an English
`message` for every other error on that endpoint (a validation 400 or a 500), and have done
since §2. Third, the sentence names the problem, which the generic message didn't.

The content type changes from `text/plain` to `application/json`. That change is exactly
the change of type the search was about: Dio decodes a JSON response into a `Map`, and a
`text/plain` one into a `String`. Every shipped lockfile pins the same Dio (5.8.0+1, the same
hash). That version decodes `application/json` and any `+json` type. No build overrides the
response type for an API call.

### What was checked to stay as it was

- **The 401 verdict.** `Unauthorized("Invalid username or password.")` and the refresh
  endpoint's `Unauthorized("The refresh token is invalid or has expired.")` are
  `UnauthorizedObjectResult`s. They carry no `WWW-Authenticate` header, and the filter adds
  none. §5 still holds: the header decides whether a session ended, and the body never does.
  `classifyAuthError` reads `error` first and the status after it, and the new body has no
  `error`, so a wrong password is still `invalidCredentials`.
- **Pages and forms.** The reset, confirm-email, verify-email, invite and cancellation pages
  are `ContentResult`s. The two `[SkipStatusCodePages]` actions in `AuthController` and the
  `CancellationController` return only pages, plus a bodiless 415. The filter acts only on an
  `ObjectResult`, so none of them changes.
- **The Playwright suite.** It reads no API error body. `app-boot.spec.ts` checks statuses and
  the manifest.
- **Success bodies.** `Ok("Password updated successfully.")` is a 200, and the filter acts
  only from 400 up.

### Why the filter and not fifty-five edits

The alternative was what §6 had suggested: change each refusal to a coded object, such as
`NotFound(new { error = "workout_not_found" })`. That would mean fifty-five edits, and each
one would invent a code that no client asks for. It would also add an `error` key where none
existed, and `error` is the one key every reader in §1 does branch on. Wrapping the string
keeps the wording the refusal already had. It needs one change in the one place a test can
pin. A text refusal added tomorrow gets the shape without anyone remembering to give it one.
A code is still the right change for a refusal that a client needs to tell apart from
another. That change is made for that endpoint, when a client needs it.

### Why the tests had nothing to say, again

Every controller test calls the action itself. It sees a `NotFoundObjectResult` whose value
is the string `"Workout not found"`, before any filter runs, which is why those tests needed no
edits. So a test of the shape has to go through MVC. `ApiErrorShapeTests` starts a
`TestServer` with `AddApiErrorShapes`/`UseApiErrorShapes` and one controller that refuses in
text, as the API's controllers do. It checks that the answer is JSON with that `status`, that
`message` is the text, and that `errors` is an empty object. On the code before this change it
fails: the answer was `text/plain`.

A first version of that test declared its controller inside the test class. MVC doesn't
discover a nested controller, so every request was an unknown route. Status code pages
answered `application/problem+json` with the message "Not Found", and the test failed on the
message for a reason that had nothing to do with text refusals. A test written to pass would
have passed it.

### The lesson

"This would change the type" is a claim about readers, and readers live in every build still
installed, not only in today's source. The one reader that noticed this change had already
left `lib/`; only searching each release tag found it. Before reshaping an answer a
shipped client gets, search the tags, not the working tree.
