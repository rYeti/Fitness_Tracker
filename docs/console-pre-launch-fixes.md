# Seven Trainer Console fixes found while recording the demo

Recording a demo video is a cheap way to find the bugs a trainer meets in the first five minutes. Seven came out of one session. None of them was a type error, none failed a test, and most had the same shape: **the code was right for the case it was written in and nobody had looked at the case next to it.**

## 1. English exercise names in the German console

The trainee app has had `localizedExerciseText` since the exercise catalogue got German names. The console never called it, because the console doesn't read exercises from the device: it reads DTOs, and the DTOs were filled by `GetNamesByIdsAsync` and `GetNamesByWorkoutExerciseIdsAsync`, which selected `Name` and nothing else. A column that exists on the entity and is simply not selected is invisible to the compiler and to a test that asserts on the English name, which was every test.

The picker was the odd one out: its DTO did carry `NameDe`, and the Flutter model dropped it on parse. So the same bug had two different causes depending on the screen.

The fix returns an `ExerciseNames(Name, NameDe)` pair from the lookups (one query, not a second one for the German names, because `docs/trainer-console-loading.md` counts queries on console read paths), adds `ExerciseNameDe` beside `ExerciseName` as a new field (never replacing one, `docs/api-error-shapes.md` has the same rule for bodies), and gives the console one function, `consoleExerciseName`, that every screen calls. A blank German name is stored as `""`, so the lookup turns it into null and `localizedExerciseText` treats blank as missing.

**The lesson:** when a field is added to an entity for one client, grep every projection of that entity, not every use of the field. Nothing refers to what was forgotten.

## 2. "Verpasst" on a session that can still happen

`DeriveStatus`'s own comment said callers must exclude future-dated workouts, because "nothing logged" is only a miss once the day has passed. The caller included today on purpose (the cutoff is the first instant of tomorrow). The comment and the call site each held half of the rule.

A third state, `Planned`, is the honest answer. "Ended" is `ClientDayWindow.HasEnded`: the server doesn't know the client's zone, so a day is over once it is over in UTC-12, 12 hours after the UTC midnight that follows it. The price is that, in Europe, yesterday's unlogged session reads Planned until noon UTC. Wrongly calling something missed accuses the client; calling it planned for a few hours costs nothing. `Planned` is last in the enum because a shipped console indexes `SessionStatus.values` by ordinal and reads an index it doesn't know as "partial". The badge uses the warn tone: `StatusTone` has no neutral one and adding one for a single badge wasn't worth a new tone.

## 3. "Nachricht an Mehmet" opened nobody

The button set the shared active client and switched section. `MessagesScreen` never read the active client; it opened a thread only on a tap, and whether the thread showed on a phone was a local bool. Two pieces of state ("which client is active" and "which thread is open") were assumed to be one.

The first fix opened the thread from the shell, and the browser showed it still didn't work. A `print` in `openThread` said it had succeeded; a second one in the screen said the provider it was reading had no thread. They were two different `ChatProvider`s. After a sign-in the login screen pushes `PostAuthHome` imperatively, on top of a router page that is still the login page. The first section change calls `GoRouter.go('/console/…')`, which builds a page for the `/console/:section` pattern: a second console, with its own chat connection and its own selections, which becomes the one on screen (`docs/trainer-console-route-collision.md` describes the same family of problem). The thread was opened in the console being replaced.

Sharing a page key between `/` and `/console/:section` did not help, because the first console is not a router page at all. What survives the swap is the address, so "Message client" now goes to `/console/messages?client=<id>` and `TrainerConsoleHome.initialClientId` applies it in whichever console the router lands on (only if it is shaped like a Guid; the hub checks membership itself). The local call stays for the case where no swap happens. `MessagesScreen` also asks the provider whether a thread is open (open, still joining, or failed to join, so a retry stays on screen) instead of keeping its own flag, so there is one owner for "is a thread open".

**The lesson:** state set on "the console" is set on one instance of it. When a route can build the same widget twice, a request that has to outlive the swap goes in the address, not in a provider. And a unit test that mounts the console directly never sees this: it has no router in the tree.

## 4. Layout chosen by the screen, spent by the pane

`Breakpoints.isDesktop` is true above 1024 px *window* width. At 1080 px the sidebar (240) and the programme list (280) leave a pane of about 470 px, and the layout decisions made for a 1440 px window were made for room that wasn't there. The programme card and the day editor now use a `LayoutBuilder` and their own width. The same rule applies to any widget that sits beside other panels: **ask the space you have, not the screen you are on.** The thresholds (520 px card, 640 px pane) are checked by looking at 1080 and 1440 px in both languages (`docs/text-wrap-check.md`); no test asserts a wrap.

## 5. Klienten and Kunden

One word, two translations, seven strings. The German console says "Kunden" 66 times; the generated `app_localizations_de.dart` is committed, so the strings were changed in both the ARB and the generated file.

## 6. A card announced as a progress bar

`AppCard` gave a tappable card the button role but no label and didn't exclude its children, so the `LinearProgressIndicator` inside surfaced as its own node and was what a screen reader said. `AppCard.semanticLabel` makes one announcement for the card and leaves the children out. A label also excludes the children's own semantics, which is why it is opt-in: only a card whose content is fully summarised by the label should set it.

## 7. A 500 for a missing parameter

`[FromQuery] DateTime date` binds a missing value to `0001-01-01`. The service then subtracts days from it and throws, and the exception handler answers 500. The type said "required" and the binder said "optional". Both actions now take `DateTime?` and answer 400 `date_required` in the coded-object shape. The Flutter client always sends `date`, so only direct callers met it.

**The lesson:** a non-nullable value type in a query string is optional with a default nobody chose.

## How it was checked

`dotnet test` (797), `flutter analyze` (no errors) and `flutter test` (1227) pass, and so do the repository's own Playwright specs (30). The fixes were then driven in a real browser (German locale, 1440 and 1080 px) against a local API seeded with `e2e`'s `seed-review-data.mjs` from git history: today's session reads "Geplant" and yesterday's "Verpasst"; a roster card is one button named "Robert Meyer, Upper / Lower, 0%" with no progress bar in the tree; "Nachricht an Robert" opens his thread straight after a sign-in; the programme title and "Tag speichern" stay on one line at 1080 px; no "Klient" is left on the Programmes page; the Workout Builder shows "Bankdrücken". A request without `date` answers 400 `date_required`. Catalogue exercises with no stored German name (the seeded programme's) correctly stay English.

Not checked: a screen reader itself (only the semantics tree), the phone layouts, and a restored session instead of a fresh sign-in. `dart format` was not run.
