# A trainer's targets that outlived the trainer

A trainer sets a client's calorie and macro targets from the console, and those targets
replace the client's own goal on their phone until the relationship ends
(`docs/trainer-nutrition-targets.md` §6). Ending it, by either party or by the client
accepting a new trainer, clears the targets in the same save. That rule was written,
tested and true for every request that ran on its own. It was not true for two requests
that ran at the same time: a targets write from the console and the end of the
relationship could interleave so that the write committed after the clear, and the client
was left locked to targets set by someone who could no longer see them, change them or
take them away.

Line references are to the commit that introduces this document.

---

## 1. The two halves of the race

The console's `PUT nutrition-targets` went through
`TrainerClientNutritionService.SetClientNutritionTargetsAsync`, which did two things in two
separate statements with no transaction around them:

1. `IsActiveTrainerOfAsync(trainer, client)` — a read of the relationship row;
2. `UserSettingsRepository.SetTrainerTargetsAsync` — load the client's settings, write the
   nine target columns, save.

`TrainerClientRepository.RemoveRelationshipAsync` (and `AcceptInviteAsync`, when accepting a
new trainer revokes the old one) did the mirror image:

1. `NutritionTargets.ClearWhereAsync` — a read of the settings rows holding this trainer's
   targets, cleared in memory;
2. `rel.Status = Revoked` and one `SaveChanges` for both.

Each request reads what the other writes. That is the textbook shape of a *write skew*: two
transactions that never update the same row, each making a decision from a row the other
is about to change. There are two ways it goes wrong.

| Order | What the trainer's write saw | What the removal saw | Left behind |
| --- | --- | --- | --- |
| write checks → removal commits → write saves | Active | no targets yet, nothing to clear | targets, relationship Revoked |
| removal reads targets → write commits → removal saves | Active | no targets yet, nothing to clear | targets, relationship Revoked |

The first row is the one anyone would think of: the check passed, then stopped being true.
The second is the one a fix aimed only at the first misses. Putting the Active check into
the targets write, however tightly, does nothing if the removal has already decided there
was nothing to clear before the write committed.

The consequence is not cosmetic. The client's app replaces their own goal with the
trainer's targets and shows them read-only with "Set by your trainer"; the client has no
way to clear them, and the trainer who set them now gets 404 from every console endpoint
for that client, the `DELETE nutrition-targets` included. The targets stay until the client
accepts another trainer.

## 2. Why the compiler and the tests had nothing to say

Every step is correct on its own, and every test ran the steps one request at a time,
which is the one schedule in which they are also correct together. The suite's
`RemovingTheRelationshipClearsTheTargets` sets targets, *then* removes, and passes.

The lead that found this said it needed Postgres rather than the suite's SQLite. That is
half right. SQLite has one writer at a time, so two real threads cannot produce this
interleaving there, and nothing in the test fixture runs two requests at once. But the
interleaving itself is just an order of statements, and the suite already has a tool for
playing an order deterministically: `InterleavedCommit`
(`FitTracker.Api.Tests/InterleavedCommit.cs`) runs another request's SQL on the request's
own connection immediately before its first `INSERT`/`UPDATE`/`DELETE`. Everything the
call read before that point was read before the other request committed; everything it
writes afterwards comes after. That is precisely the window a check-then-write race lives
in. The three tests in `TrainerNutritionTargetTests` (section "A write and the end of the
relationship, interleaved") use it:

- `ATargetsWriteTheRelationshipEndedUnderneathWritesNothing` — the PUT passes its check,
  the injected statement revokes the relationship, the PUT writes. Before the fix the
  targets landed.
- `RemovingTheRelationshipClearsTargetsCommittedAfterItsCheck` — the removal runs with the
  trainer's targets injected before its first write. Before the fix its first write was
  the save, after it had already looked for targets and found none.
- `AcceptingANewTrainerClearsTargetsCommittedAfterItsCheck` — the same through
  `AcceptInviteAsync`.

All three failed with "Value is not null" before the change and pass after it.

What SQLite cannot show is the locking that makes the fix correct under real concurrency
on Postgres; §3 explains that part from Postgres's own rules rather than from a test.

## 3. The fix: both sides take the relationship row before they read

`NutritionTargets.LockRelationshipsAsync` is a no-op update of the relationship rows a
predicate selects (`SET "Status" = "Status"`), answering how many rows matched. Both sides
call it first, inside a transaction that stays open until their save commits:

- `SetTrainerTargetsAsync` locks `TrainerId == trainer && ClientId == client && Status ==
  Active`, and writes nothing (returns null) if no row matched.
- `RemoveRelationshipAsync` locks the relationship by id, then reads it and the targets to
  clear.
- `AcceptInviteAsync` locks the client's Active relationships, then revokes them and reads
  the targets to clear.

Under Postgres's default READ COMMITTED isolation, two facts make this close both rows of
the table above:

1. **An `UPDATE` waits for a row another open transaction has updated, and then
   re-evaluates its `WHERE` against the version that transaction committed.** If the
   removal locked first, the targets write waits; when the removal commits `Revoked`, the
   write's predicate (`Status == Active`) no longer matches, it updates zero rows and
   writes nothing. The guard is asked again *after* the wait, by the statement that holds
   the lock — not answered from a read made before it.
2. **Each statement in a READ COMMITTED transaction takes a fresh snapshot.** If the
   targets write locked first, the removal's lock waits for it to commit; the removal's
   next statement — the read of targets to clear — then sees the committed targets and
   clears them.

Whichever arrives second sees what the first committed. That is the whole fix, and it is
the repo's standing rule from `docs/sync-architecture.md` (a guard like "no logged sets"
is repeated in the delete's own predicate, never checked in an earlier read) applied to a
guard that spans two tables: the guard is repeated in the write's own transaction, by the
statement that takes the row the other side changes.

The service's earlier `IsActiveTrainerOfAsync` stays. It answers the common case (a
trainer who was never this client's trainer) with a 404 before a transaction is opened,
and it is no longer the only thing standing between the trainer and the write.

## 4. What was rejected

**A transaction around check and write, and nothing else.** Under READ COMMITTED this
changes nothing: the check is still a plain read that takes no lock, and the removal never
touches the settings row when there is nothing to clear, so the two transactions never
conflict. It would look like a fix and pass the first test in §2.

**SERIALIZABLE isolation.** Postgres would detect the write skew and abort one side with a
serialization failure, which is correct but moves the problem: every caller would need a
retry loop, and the removal and invite-accept paths have none. A lock is cheaper to reason
about than a retry.

**`SELECT … FOR UPDATE`.** Equivalent on Postgres, but EF has no portable way to write it
and SQLite has no such syntax, so the tests could not run the code path at all. The no-op
`UPDATE` locks the same row on Postgres, takes SQLite's write lock there, and needs no raw
SQL. `TrainerClient` is not a synced row, so this bulk update needs no `TouchWhereAsync`
stamp (`docs/sync-architecture.md`).

**Locking only on the write side.** That closes the first row of the table and not the
second: the removal would still read the targets before taking anything.

**A transaction per call rather than per attempt in `SetTrainerTargetsAsync`.** That
method retries once when the user's own first settings PUT inserted their row in the same
instant (a unique-index violation). On Postgres a failed insert aborts the transaction it
ran in, so a single transaction around the loop would make the retry throw — the trap
`docs/trainer-programme-library.md` records for `ClientIds`. Each attempt opens its own
transaction and takes the lock again.

## 5. What is left

- `SendMealTemplateAsync` has the same check-then-write shape. A copy sent in the instant a
  relationship ends becomes an ordinary meal template the client owns and can delete, and
  nothing about it locks the client to anyone, so it was not changed here.
- `UserRepository.DeleteUserAsync` clears a deleting trainer's targets from a read made
  before it deletes the relationship rows. Racing it needs the trainer to set targets from
  one session while deleting their account from another; not changed here.
- No test runs two real connections against Postgres. The suite has no Postgres fixture;
  §3's argument is from Postgres's documented READ COMMITTED behaviour.

## 6. The lesson

A guard is a read, and a read is only true until the statement after it. When the thing
being guarded and the thing that invalidates the guard live in different rows, it is not
enough to move the check closer to the write: both requests have to agree on one row they
take before they look, so that whichever comes second is made to see what the first did.
Ask, for every "if X then write Y", which request writes X — and whether that request also
reads Y before it writes X.
