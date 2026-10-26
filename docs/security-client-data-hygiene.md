# Client data hygiene: what a device keeps, what a file says, what a value can be

Three findings from a source-only security audit, all about data that sits on
the trainee's phone or leaves it in a file. None of them was a crash anyone had
reported, and none of them was something the compiler or the test suite could
see. This document explains what each one was, what changed, and the rule each
leaves behind.

Line references are to the commit that introduced this document.

---

## 1. Deleting an account left the account on the phone

### What was wrong

Signing out and deleting an account look alike from the user's side: both end
on the login screen. In the code they were two different functions, and only
one of them cleaned up.

`confirmAndSignOut` (`lib/feature/auth/presentation/sign_out.dart`) has, for a
while, emptied the device on the way out: every synced table through
`AppDatabase.clearAllUserData` under the `SyncLease`, the per-account
SharedPreferences (`clearPerAccountPrefs`), the decrypted chat media library
(`AttachmentStore.clearAll`) and the trainer's demo videos. Its doc comment
explains why: rows left on disk sit under the next account's bearer token, and
a sync in that window pushes one person's workouts into another person's
account.

`_deleteAccount` in `settings_screen.dart` called the API, reset the access and
check-in providers, disarmed the plan reminder and logged out. It never touched
the database, the preferences or the attachment library. After a successful
deletion the phone still held the deleted account's workouts, meals, weights,
body measurements, settings, and every progress photo and voice note it had
ever opened in chat — decrypted, in app-private storage.

The only thing standing between that data and the next person to use the app
was the login-time backstop in `login_screen.dart` and `register_screen.dart`:

```dart
final lastUserId = prefs.getString('last_logged_in_user');
if (lastUserId != null && lastUserId != newUserId) { /* clear the database */ }
```

where `newUserId` was `next.user!.username`. A username is not an identity. A
deleted account frees its username, and the next person to register it on the
same phone is somebody else who happens to have typed the same word. The
backstop compared equal, nothing was cleared, and the new account opened on the
old account's rows — with every pending row pushed into the new account by the
next sync, because a pending row is pending regardless of whose token sends it.
Even when the usernames differed, the backstop cleared only the database, so
the attachment library and the demo videos survived every path that skipped the
sign-out wipe (an expired refresh token, a crash halfway through signing out).

### Why nothing caught it

There was nothing to catch. Each function was correct about what it did; the
defect was a call that was never made. A missing call has no type, produces no
warning, and no test fails for code that isn't there. The two exits had simply
been written at different times, and when the sign-out wipe grew to cover chat
media and demos, nothing pointed at the other exit.

The username comparison has the same shape as the rule in
`docs/sync-architecture.md` — "a name, a position or a response index is not an
identity" — applied to accounts instead of rows. It held for as long as
usernames were never reused, which was true right up until account deletion
shipped.

### What changed

The wipe is now one function, `clearAccountFromDevice(db, goals:, demos:,
attachments:)` in `sign_out.dart`, and every way out of an account goes
through it:

| Path | Before | After |
| --- | --- | --- |
| Sign out | full wipe | `clearAccountFromDevice` |
| Delete account | nothing | `clearAccountFromDevice`, after the API answers success |
| Login/register backstop | database + prefs only, keyed by username | `clearAccountFromDevice`, keyed by user id |

The deletion path does not try to push pending changes first, as sign-out does:
there is no account left to push to. It clears only after the API has said the
account is gone — on a refused password or a 503 `subscription_not_cancelled`
the account still exists and the device keeps its data.

The backstop now asks `isDifferentAccount(prefs, user)` and records the account
with `rememberAccount(prefs, user)`. Those compare the server's user id, stored
under a new key, `last_logged_in_user_id`. The old `last_logged_in_user` is
still written, so a downgrade to an older build behaves as it did.

### Decisions that aren't obvious

**Why a new preference key, with a fallback to the username.** Reusing
`last_logged_in_user` for the id would make every upgraded phone see a
"different" account on its next login (an id never equals a username) and wipe
the database once. After an ordinary sign-out that costs nothing — the database
is already empty — but after a refresh token expired mid-session it would
discard that user's unsynced edits. So a phone that has only a username on
record compares usernames one last time, and records the id for every login
after. The residual gap is narrow: an account deleted on an *older* build,
whose username is re-registered on the new build before anyone else signs in.

**Why the chat identity key is not deleted with the account.**
`docs/chat-encryption.md` §3 keeps the private key across sign-out on purpose,
and the question was whether deletion is different. It is different in intent —
nobody is coming back to read those messages — but the key is already harmless
to whoever signs in next: `ChatKeyStore.ensureRegistered` compares the stored
owner with the id the server reports and regenerates on a mismatch, and a
re-registered username gets a new id. The server deletes the account's
conversations, so the key decrypts nothing that can still be fetched. Wiping it
would have meant adding a new public operation to the key store for no change in
who can read what; it was left alone.

**Why the backstop now runs the full wipe.** It exists for paths that never
reached the sign-out wipe, and those paths left the chat media and demo videos
behind just as they left the rows. Running one function from all three places
also means the next thing added to the sign-out wipe reaches the other two
without anyone having to remember them.

### The rule

> **Every way out of an account goes through `clearAccountFromDevice`.** A new
> exit (a forced logout, a server-side ban, a "switch account" button) calls it
> rather than a hand-picked subset. And an account is identified by its server
> id, never by a name the user chose — a name can be given up and taken by
> someone else.

Tests: `test/auth/account_wipe_test.dart` (a freed username registered again is
a different account; an old phone with only a username falls back to it; the
wipe empties the database, the per-account preferences and the attachment
library).

---

## 2. A CSV export could carry a formula

### What was wrong

Settings → Export writes workouts, nutrition, weights and measurements as CSV,
for the user to open in a spreadsheet. Several of the text cells were written
by someone other than the user: an exercise a trainer created through the
console (the trainer's text is copied to the client's phone), a food name from
Open Food Facts, notes. A spreadsheet treats a cell that starts with `=`, `+`,
`-` or `@` as a formula. `=HYPERLINK("https://…","Bench")` becomes a link,
other functions can fetch a URL with cell contents in it, and a leading tab or
carriage return can hide the character from a naive check. This is the
well-known "CSV injection" class: the export is the delivery vehicle, the
spreadsheet is what executes.

### Why nothing caught it

CSV has no types. `ListToCsvConverter` quotes what needs quoting for CSV, which
is all it promises; it knows nothing about how Excel will read the result. The
existing export tests (none, for the CSV paths) would have passed either way,
because the file is perfectly valid CSV.

### What changed

`DataExporter._toCsv` now passes every cell through `_cell`, which prefixes a
`'` to any **string** starting with `=`, `+`, `-`, `@`, a tab or a carriage
return. Every spreadsheet shows such a cell as text. Numbers are not strings,
so a negative weight stays a number a spreadsheet can sum.

The neutralising happens at the one function every export goes through rather
than per column. A per-column list would have to be kept in step with every
column added later, and the failure — one column forgotten — would again be
invisible.

**Rejected:** refusing such names on the server. Leading `-` and `+` are legitimate
text ("-5 kg cut", "+1 rep"), Open Food Facts names never pass through our API,
and the risk exists only at the point the text is handed to a spreadsheet — so
that is where it is handled.

### The rule

> **Text going into a CSV goes through `_toCsv`**, and a cell's type decides
> its treatment: a number stays a number, a string that a spreadsheet would
> evaluate is made inert.

Tests: `test/core/data_export/data_exporter_csv_test.dart`.

---

## 3. An exercise type the app has no name for

### What was wrong

An exercise's `Type` travels as an integer — an ordinal of the app's
`ExerciseType` enum (0 strength, 1 cardio, 2 flexibility, 3 calisthenics). The
API took any `int` in `ExerciseRequestDto.Type`, including from the trainer
console's create-exercise endpoint. That exercise is copied to the client and
pulled onto their phone, where it was stored unchanged and read back as
`ExerciseType.values[data.type]` in `ExerciseDao.entityToModel`. A value of 99
throws a `RangeError` there — on every screen that lists the exercise or loads a
workout that uses it. One trainer request could make a client's workout screens
unusable until the trainer fixed the exercise.

### Why nothing caught it

An `int` is an `int`; nothing in C# or Dart connects it to the length of an
enum on the other side of the wire. `docs/logged-set-sync.md` had already met
this exact shape for a set's type and side, and clamps those ordinals where they
enter the device database (`_setTypeOrdinal`, `_setSideOrdinal`). The exercise
pull was written separately and did not.

### What changed

Both ends, because each covers what the other can't:

- **API:** `[Range(0, 3)]` on `ExerciseRequestDto.Type`. A bad value is now a
  400 from model validation, for the trainer console and the trainee's own
  pushes alike. No shipped app is affected: the app only ever sends
  `ExerciseType.index`, which is always in range, so no dirty row can be stuck
  behind this check.
- **Device:** `exerciseTypeOf(Object?)` in `lib/core/models/exercise.dart`
  reads an ordinal and treats anything it doesn't know as strength. The pull
  (`_syncSystemExerciseIds` and `_pullCustomExercises`) clamps with it where the
  value enters the database, as the repo's rule asks; `entityToModel` and
  `Exercise.fromMap` read through it too, because a phone that already pulled a
  bad row before this change has it stored, and a value the server can still
  hold from before the validation will keep arriving until someone edits it.

Clamping to strength rather than dropping the exercise follows
`parseMuscleGroups`' reasoning: a type is a label, and losing it is far better
than losing the screen — or, worse, the exercise and the logged history that
points at it.

### The rule

> **An enum ordinal from the server is clamped where it enters the device
> database, and validated where the API accepts it.** Neither alone is enough:
> the device must survive values already stored, and the API must not keep
> handing out values a device has to survive.

Tests: `FitTracker.Api.Tests/ExerciseTypeRangeTests.cs`,
`test/gym/exercise_localization_test.dart` ("a type this build has no name for
reads as strength"), `test/sync/sync_service_test.dart` ("a pulled exercise
with an unknown type is stored as strength").

---

## What these have in common

Each was a value crossing a boundary — an account leaving a device, text leaving
the app for a spreadsheet, an integer leaving the trainer's browser for the
client's phone — and each boundary had been handled on one path and not its
sibling. Sign-out wiped, deletion didn't; the set pull clamped, the exercise
pull didn't. The fix in each case was to make the boundary a single function
that every path goes through, so the next sibling inherits the handling instead
of having to remember it.
