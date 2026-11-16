# Tests: what they are for here, and why two in five were removed

This document covers the November 2026 cut that took the three test suites
from about 2,700 tests to about 1,900. It explains what counts as a test worth
keeping in this repo, the five kinds of test that were removed and why none of
them ever showed up as a problem, and the few that were kept on purpose even
though they don't fit the definition. It is written to be read on its own,
before you add a test.

Line references are to the commit that introduced this document.

---

## 1. What was there

| Suite | Before | After | Run after the cut |
|---|---|---|---|
| Flutter, `fittnes_tracker/test` | 174 files, 1,794 cases, 44.5k lines | 139 files, 1,229 cases, 31.7k lines | 1,216 passed, 17 skipped (SQLCipher file tests without the library) |
| C#, `FitTracker.Api.Tests` | 76 files, 853 methods, 19.9k lines | 67 files, 678 methods, 16.6k lines | 791 passed (a `[Theory]` counts once above, once per row here) |
| Playwright, `e2e/tests` | 17 specs, 55 tests | 1 spec, 10 tests, plus the empty `seed.spec.ts` template | 30 passed (10 tests × 3 viewports) |

About 16,000 lines of test code went. Every suite was green before the cut and
is green after it. That is the first thing to understand: a green suite says
nothing about whether its tests are worth having. Nothing in a test runner
reports that a test checks something nobody cares about, checks the same thing
as another test, or never runs.

## 2. What a test here is for

A test earns its place when it pins **one rule of a feature, through the code's
public surface, by what that code does**. Two questions decide it:

1. **If someone broke the feature, would this test fail?** If not, it isn't
   checking the feature.
2. **If someone rewrote the code without changing what it does, would this test
   still pass?** If not, it is checking the code, not the feature, and it will
   be "fixed" by editing the test the first time anyone refactors.

The examples that pass both questions are most of what is left:

- a meal is one row per user, day and category;
- a dirty row is held back by the pull and remembered for a re-read;
- a Free licence never grants Pro;
- a lapsed trainer is read-only;
- an IV is never reused;
- a 410 deletes a row unless history hangs on it;
- an amount under 1 g is refused.

These rules are written in the docs. If a test breaks, it is because someone
broke one of them.

A widget test can pass both questions as well. "A free user can't add a second
plan" is a rule, and the only way to reach it is through a screen. About 200
widget cases stayed for that reason. Here is the line: a widget test that
checks *a decision* stays. A widget test that checks *a layout* went.

## 3. The five kinds that were removed

### 3a. Tests that read the source code

These were tests like:

- `web_int_portability_test` grepped `lib/` for a shift past 31 bits;
- `InfrastructureFilesTests` read the Dockerfile, the workflows and nginx;
- `NutrientKeyParityTests` opened a Dart file from the C# suite;
- `seed_versions_test` compared a constant with a JSON asset;
- the arb "every failure has wording in both languages" loops;
- `EverySyncedRootHasAnArea` and its two siblings.

Each of them was written straight after a real bug. They look like tests and
they run like tests, but they are lint rules. They don't exercise a feature;
they check how the code is written. Their cost doesn't show on any one day:

- each one is a hand-kept list or pattern that has to be edited whenever the
  code it reads is restructured;
- the regex in each one decides what counts as a violation, and nothing checks
  that regex.

`web_int_portability_test` refused `1 << 32`. It would not have caught the same
bug written as `pow(2, 32).toInt()` behind a helper, which breaks the same way.

The bugs they came from were real, and the rules still stand: CLAUDE.md still
states each one. What changed is where a rule lives. It now lives in review and
in the doc that explains it, not in a grep that looks like a test.

### 3b. Tests of pixels, colours and strings

These were the contrast ratios (`contrast_test`, `seat_meter_theme`), the
44 px tap targets, "fits at 360 dp in German", "the picker opens under the
plan name", "a day card is one button to a screen reader", "the icon keeps its
tone", and every assertion of the form "this text is on screen".

About 350 Flutter cases were like this, a fifth of the suite. They failed
whenever someone changed the design on purpose. A redesign broke dozens of
them, and the fix was always to update the expected value, so they caught
nothing. Some of them checked a value against a value. For example,
`contrast_test` checked that a *token pair* passed AA, and `theme_provider.dart`
already recorded that this could not see whether a screen used that pair. The
real failures were found by looking at the rendered app (`docs/text-wrap-check.md`,
`docs/test-phone-findings-2026-10.md`), not by these tests.

Accessibility and contrast are still not negotiable (CLAUDE.md, *UI/UX
Conventions*). They are checked where they can actually be seen: on a phone,
in both themes and in German, before a screen ships.

### 3c. The same rule, tested twice

These cases tested a rule at a second layer after a unit test already pinned
it. Some examples:

- `food_item_limits_test` already pins every food range, so the portion
  sheet, the custom-food dialog, the meal-template portion and the food-detail
  screen did not each need to test "0 g is refused" again;
- plan run-out is a function (`planRunOut`), so it did not need testing again
  in the dashboard, Client Detail, the builder banner and the Gym-tab banner;
- `ChatControllerTests` re-ran `ChatServiceTests` through a controller that
  only passes calls through;
- `BodyMeasurementTests` repeated three `ClientIdCreateTests` cases that
  already loop over every service.

A duplicate looks harmless, but it costs twice when the rule changes. Worse,
the two copies drift apart. Then a reader can't tell which one is the
specification. `docs/trainer-console-duplicate-rows.md` describes that drift
in production code; tests drift the same way.

### 3d. Tests that replay one old bug's mechanics

These tests asserted how something is done, not what it achieves:

- "joins each group exactly once", "a read in flight is joined, not repeated",
  "reads the list once";
- "costs the same number of queries however long the roster" (ten of these);
- "a trainer's second join reads no licence", "progress in steps, not every
  callback";
- the four "…JustBefore" interleavings and the write-count tests;
- the twenty-odd schema 37–51 upgrade replays.

Each one was written while fixing a bug, and each was right on that day. But
each pins the fix, not the behaviour. Take "exactly once": the behaviour is
that nothing is duplicated, and "exactly once" is one way to get there, so the
first refactor that gets there another way fails the test. Query counts pin
one query plan. Upgrade replays pin a migration that has already run on every
phone that was ever going to run it.

This is the kind most worth recognising, because it is the kind a careful
engineer writes. Section 6 says what to write instead.

### 3e. Browser specs that never ran

15 of the 17 Playwright specs were gated on `AUDIT`, `E2E_API` or `WRAP_CHECK`.
CI sets none of them. Every push reported those specs as skipped, and a
skipped test reads as green. CLAUDE.md called check 7 of
`test-phone-findings.spec.ts` "the one that catches a browser that never
syncs", but it had never run in CI.

They were manual audit tools: screenshot sweeps, wrap probes and seeded-API
walkthroughs. They were useful the day they were written, and git history
still has them. They are gone from `tests/` because a file in `tests/` claims
something is being checked. Only `app-boot.spec.ts` runs in CI, and it is the
only spec left.

## 4. What was kept on purpose

A few tests don't fit section 2. Each was kept because removing it would lose
a guarantee that nothing else gives:

| Kept | Why |
|---|---|
| `RequestLimitTests.Every_action_that_takes_a_list_body_carries_the_batch_limit` | Reflection, not a feature test. It is the only thing that stops a new list endpoint from shipping without `[BatchLimit]` (`docs/security-medium-findings.md`). |
| `ClaimsPrincipalExtensionsTests.Nothing_else_in_the_api_reads_a_callers_claims` and its two companions | A source scan. Reading a caller's id any other way is a security bug, and review alone misses it. |
| The five "every write carries the licence filter" reflection tests (`ExerciseMedia`, `TrainerMealTemplateLibrary`, `TrainerNutritionTarget`, `TrainerProgrammeLibrary`, `WeeklyCheckIn`) | `RequireEntitledLicenceFilter` is applied per action on purpose (CLAUDE.md, *Trainer licensing*). Only these tests notice when a new mutating action forgets it. |
| `TrainerLicenceTests.FreeTierNeverGrantsPro_…`, `TrainerClientServiceTests.ATraineeOfAFreeTierTrainerGetsNoPro`, the trainer-client case in `access_provider_test.dart` | The three tests CLAUDE.md names as the guard on "premium only from a paid licence". |
| `TrainerProvisioningTests`, `DeletingEachRootWritesItsTombstone` | Both are named in CLAUDE.md as the pin for a rule. |
| `e2e/tests/app-boot.spec.ts` | The GDPR rule that the bundle contacts no third party before consent, plus the CSP and the hosting contract (`docs/legal-compliance-eu-de.md` §17). Only a real browser can see either. |
| `e2e/tests/seed.spec.ts` | Not a test. It is the empty template the Playwright planner and generator agents start from (`.claude/agents/`). It never runs. |

The big sync and chat files (`client_ids`, `sync_rework`, `sync_service`,
`changes_feed`, `chat_repository`, `chat_crypto`) lost only their
upgrade-replay and mechanics cases. What remains in them is long because each
rule needs a database and a fake server to set up. It is not long because the
rules are trivial.

## 5. What the cut cost

A rule that loses its test is still a rule. These rules now depend on review
and on whoever changes the code reading the doc first:

| Rule | Where it is written | Check it by |
|---|---|---|
| No shift of 32 bits or more in `lib/` | `docs/food-details-ui.md` §8 | Review; the web build syncing at all |
| Theme colour pairs pass WCAG AA in both themes | `docs/trainee-screens-audit-2026-10.md` | Looking at the screen, light and dark |
| No label wraps or cuts at 360 px, in English or German | `docs/text-wrap-check.md` | A 360 px German run before a new label ships |
| Weight and reps stay above the action panel on 390 × 844 | `docs/trainee-screens-audit-2026-10.md` | A phone |
| `kWebBarcodeReader` names a file in `web/zxing/` | `docs/iphone-web-app.md` | Review on a `mobile_scanner` upgrade |
| `assetlinks.json` is well-formed and the manifest filter matches it | `docs/email-confirmation-and-app-links.md` | `pm get-app-links` before `RESET_LINK_URL` is set |
| API pins outlive their review date | `docs/device-encryption-and-pinning.md` | Calendar the review date |
| Every synced root has a data area and a tombstone type | `docs/sync-architecture.md` §46, `docs/trainer-body-measurements.md` §6 | The §6 checklist when adding a root |
| A read path's query count doesn't grow with the roster | `docs/trainer-console-loading.md` | Review of any new console read |
| Old schema upgrades (37–51) still apply | The migration code itself | They have run on every installed device |

Docs written before this cut still name the removed tests. Each of those docs
now starts with a dated note saying so, rather than having its history
rewritten.

## 6. The lesson

**A regression test should pin the behaviour the bug broke, not the mechanics
of the fix.**

When a bug is fixed, write down in one sentence what the user or the data
should see:

- "a set is logged once, however fast Next Set is tapped";
- "a trainer's edit reaches a device that pulled the workout before";
- "a message is delivered once when the ack and the broadcast both arrive".

Test that sentence. Don't assert the call count, the query count, the order of
calls, which private method ran, or the schema version that once carried the
bug. Those are the fix, and the next refactor will replace the fix without
breaking the rule.

The other kinds come down to the same habit. Each test should be the one place
a rule is specified:

- a grep is the right tool for a lint rule, and a lint rule is not a test;
- a pixel can be checked by eye far more cheaply than a test can keep up with
  a design;
- a duplicate means two specifications of one rule;
- a skipped test is no test, whatever colour the run is.

## 7. Adding a test from here

- **Name the rule first.** If you can't say which rule in which doc the test
  pins, don't write it.
- **Test through the public surface:** the service, the provider, the DAO,
  the function. Go through a widget only when the rule is a decision that only
  the widget makes.
- **One rule, one place.** Before writing, grep the suite for the rule. If a
  unit test already pins it, don't test it again from a screen.
- **No counts, orders or internals** unless the count *is* the rule. That is
  rare, and the doc should say so.
- **Nothing gated on an environment variable in `tests/`.** If CI can't run
  it, it is a script, and it lives in `tools/` with a README line.
- **The three exceptions in §4 are the pattern for a guard.** Write a
  reflection guard only when a missing attribute is a security hole that
  review would miss.
