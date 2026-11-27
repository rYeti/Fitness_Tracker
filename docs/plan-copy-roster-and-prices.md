# Four small things: plan copy, the hidden exercise editor, a late roster and an unpriced plan

Four findings from using the apps, each small, none of them reported by anything
automated. This note records what each one was, why nothing caught it, and the
rule it leaves behind.

## 1. "Scheduled for next days" and "1 Days"

The last step of creating a plan on the phone (the start date) ended with an
info card reading **"Scheduled for next days"**. It was meant to say that the
plan's sessions get laid out from the chosen date, but it named no number,
and the number was right there: the plan's length in weeks, chosen one step
earlier. It now reads **"Sessions are scheduled for 12 weeks from this
date."** (`planScheduledForWeeks`, a plural on `_durationWeeks`). The card is
only shown in Cycle mode, which is the only mode that schedules anything.

The Progress screen's streak tiles built their value as
`'${streak} ${l10n.days}'`, with `days` a bare "Days". A one-day streak read
**"1 Days"**. The fix is the ICU plural every other count in the app already
uses: `streakDayCount` ("1 day" / "5 days", "1 Tag" / "5 Tage"). The bare
`days` string had no other reader and is gone, so the pattern can't be reused
by accident.

**Why nothing caught it.** A string concatenated from a number and a word is
valid at every level a tool checks: it compiles, it renders, a test that looks
for "5 Days" passes. Only the singular is wrong, and only in one of the two
languages' grammar. **The rule:** a count shown with its noun is one plural
message, never a number glued to a word.

## 2. Adding exercises was under "More Options → Edit Details"

On the Workouts list, tapping a plan opened the same bottom sheet as its ⋮
button: Edit name, **Edit Details — "Description & Duration"**, Delete. "Edit
Details" was in fact the plan editor, the only place to add, remove or reorder
exercises, but its label and subtitle described a dialog that no longer
existed. That dialog (`_showEditDetailsDialog`, which edited a description and
a duration) was still in the file, called by nothing; it was the reason the
label said what it said.

Now tapping a plan opens its editor directly (`_openEditor`), and the sheet's
entry is **"Edit Workout — Workouts, exercises and sets"**. The dead dialog and
its write are deleted, along with the `editDetails` and
`descriptionAndDuration` strings, which only it and the stale label used.

**Why nothing caught it.** A label is not checked against what its button does,
and a dialog nobody opens still compiles. **The rule:** when a
feature moves behind a button, rename the button for where it goes now, and
delete the code it used to open in the same change.

## 3. The roster updated late

A client who accepted an invite, or left their trainer, appeared on (or
vanished from) the console's roster only when the trainer next switched back
to the tab, or 30 s after the previous focus refetch. Everything else on the
roster updated about three seconds after the client did something.

The live updates (`docs/sync-architecture.md`, part four) are driven by
`ChangedDataLog`: every save of a *synced* row records its owner and area, and
`LiveUpdateNotifier.NotifyAsync` sends `ClientDataChanged` to that owner's
Active trainers once the request has committed. A `TrainerClient` row is not a
synced root. It is not in `DataAreas`' table, so accepting an invite or ending
a relationship recorded nothing, and the trainer was told nothing. Only the
fallback (focus, reconnect) ever caught it, which is exactly what the fallback
is for, and why it looked like slowness rather than a bug.

The fix adds `LiveUpdateNotifier.RosterChangedAsync(trainerId, clientId)`,
called by `TrainerClientController` after a successful join (to the new
trainer) and after a successful removal (to the trainer of the ended
relationship, whichever side ended it). It sends the same event with **no
areas**. That shape was already in the protocol: `ConsoleLiveUpdates._onChange`
pokes the roster for every event and the panes only for the areas it names,
and `ClientDataChange.tryParse` keeps an event whose areas it doesn't
recognise. So every console already shipped refetches its roster and nothing
else, and no client change was needed.

Two decisions worth naming:

- **Sent to the trainer of an ended relationship.** The usual rule is that an
  event goes only to Active trainers. This one carries a client id the trainer
  already had and nothing else, and the roster refetch it triggers goes
  through `GetClientsAsync`, which reads only Active rows. Not telling them is
  what left a departed client on screen.
- **Not routed through `ChangedDataLog`.** Giving relationships an area would
  make every console pane that listens for areas think about them, and the log
  resolves owners to *Active* trainers, which is the wrong set for a leave.
  A direct send, after the save, is the whole requirement.

`RemoveRelationshipAsync` now returns the ended `TrainerClient` (null when
there was none to end) instead of `bool`, because the controller needs the
trainer and client ids to address the event.

**Not covered.** When a client accepts a new trainer's invite while they have
an Active trainer, the repository revokes the old relationship in the same
save; that old trainer is not told, and still waits for their fallback. A
pending invite revoked by the trainer has no client, so it sends nothing (the
trainer's own console already reloads its invite list after the call).

**Why nothing caught it.** The fallback made a missed event cost freshness,
never correctness, by design, so no test could fail on it. **The rule:** a
write that changes what the roster *lists* (not just what a client logged)
has to tell the trainer itself; the change log only sees synced rows.

`LiveUpdateTests.AJoinOrALeaveTellsThatTrainerToRefetchTheRoster` pins the
shape: one send, to that trainer's group, with the client id and no areas.

## 4. The trainer never saw a price before Stripe's page

The console's "Change plan" list showed each tier's name and seat count, and a
tap went straight to Stripe Checkout. The first time a trainer saw what Solo
costs was on Stripe's page, after leaving the app.

Prices live only in Stripe, on purpose (`docs/trainer-licensing.md`): the code
maps a price *id* to a tier so the ladder can be retuned in the dashboard
without a release. The fix keeps that. A new
`GET api/TrainerLicence/prices` (trainers only, `not_a_trainer` otherwise)
reads each purchasable tier's configured price from Stripe
(`PriceService.GetAsync`) and answers `[{tier, unitAmount, currency, interval,
intervalCount}]`. `TrainerLicenceService.GetPricesAsync` caches the answer for
an hour in the existing `IMemoryCache`, so opening the plan screen doesn't cost
a Stripe call each time and a retune still shows within the hour. A read that
fails is logged and **not** cached, so the next load asks again rather than
hiding prices for an hour.

On the console, `TrainerLicenceProvider.loadPrices()` runs beside `load()` when
the plan screen opens, and is deliberately separate from it: a price is a
courtesy, so a failed read leaves the tiers unpriced instead of turning the
whole screen into an error. Each `_TierRow` shows the price under its seat
line, formatted by the new `DisplayFormat.money` (minor units, as Stripe keeps
them, divided by the currency's own number of decimals: "€19.00" in English,
"19,00 €" in German), and always with its period, reusing the paywall's
`paywallPricePerMonth` / `…PerYear` / `…PerWeek` / `…PerMonths` strings. A
price whose period none of those strings can say is not shown at all, keeping
the paywall's rule that a price never appears without its period
(`docs/legal-compliance-eu-de.md` §19).

**Not covered.** Whether the amount Stripe holds includes VAT depends on the
price's tax behaviour in the dashboard; the screen shows the amount as Stripe
has it and says nothing about tax. If ForgeForm ever sells plans to trainers
as consumers, PAngV wants the gross price here.

**Why nothing caught it.** Nothing is wrong with a screen that has no price;
it just makes the trainer leave to find out. **The rule:** "prices live in
Stripe" means read them from Stripe, not leave them off the screen.

## Files

| Change | Where |
|---|---|
| Plan copy, streak plural | `create_view.dart`, `progress_dashboard_view.dart`, `intl_en.arb`, `intl_de.arb` |
| Plan tap opens the editor | `workouts_list_view.dart` |
| Roster event on join/leave | `LiveUpdateNotifier.RosterChangedAsync`, `TrainerClientController`, `TrainerClientRepository.RemoveRelationshipAsync` |
| Plan prices | `TrainerLicenceController.GetPrices`, `TrainerLicenceService.GetPricesAsync`, `PlanPriceDto`, `PlanPrice`, `TrainerLicenceProvider.loadPrices`, `licence_screen.dart`, `DisplayFormat.money` |
