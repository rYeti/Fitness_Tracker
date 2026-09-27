# Trainer Console: the roster toggle that did nothing on a phone

## What was wrong

The Dashboard's Clients heading carries a two-segment toggle — grid and table.
A trainer on a phone reported that it "stays in the current list view": tapping
the table segment turned it orange and left the cards exactly as they were.

The toggle itself worked. `TrainerConsoleProvider.setLayout` stored the choice
and notified, the `SegmentedButton` redrew with the new segment selected, and
`_RosterSection` rebuilt. What it rebuilt was decided by one line:

```dart
return (layout == RosterLayout.table && isDesktop)
    ? _RosterTable(...)
    : _RosterGrid(...);
```

Below the desktop breakpoint `isDesktop` is false, so the table was never
chosen, whatever the provider held. The comment above it said so — "below the
desktop breakpoint it always falls back to cards" — and a widget test pinned it
("narrow viewport keeps cards even in table mode"). The decision was deliberate;
what nobody decided was what the toggle should do meanwhile. It was still
rendered on every width, so on a phone it was a control whose only effect was
to repaint itself.

## Why nothing caught it

Every piece did what it was written to do. The provider test saw the layout
change; the rendering test saw the cards stay, and asserted that as correct.
Neither asked the question the trainer asked: *when I press this, does the
screen change?* A control and the thing it controls were tested separately,
and the gap between them — "shown here, ignored here" — belongs to neither
test. The type system can't help either: `layout` was read, so no lint flags
it as unused; it just wasn't allowed to matter.

## The fix, and the alternative

Two honest fixes were available: hide the toggle below desktop, or give the
table a form that fits a phone. Hiding it is smaller, but it takes away a view
the trainer evidently wanted — one row per client, many clients per screen —
and the grid on a phone is already a single column of tall cards.

So `_RosterTable` takes a `compact` flag, set from `!isDesktop`. Compact drops
the Programme column (the one that can't share a 360px row with a name, a
badge and a date) and shows the programme as a muted second line under the
client's name — the same place the card puts it. Client, adherence and last
session keep their columns and their shared `adherenceBadge`, so the two
widths can't disagree about a client's status. Rows keep their 44px minimum
height, which is the mobile tap-target minimum anyway.

The old test is replaced by one that toggles on a 420px viewport, expects the
`CLIENT` header and no `PROGRAM` header, then toggles back and expects the
cards.

## The lesson

A control is part of the thing it controls. If a layout, filter or mode is
unavailable at some width or for some user, the control that selects it has to
be unavailable there too — or the mode has to exist there in some form. A
fallback that quietly ignores a visible choice is the worst of both: the
screen looks responsive and does nothing, and the test for the fallback
asserts the bug.
