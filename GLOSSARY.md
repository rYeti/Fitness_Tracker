# ForgeForm

A fitness tracker for trainees, and a Trainer Console for coaches who manage a roster of
clients through it.

## Language

### Plans and programmes

**Programme**:
A trainer's own template of training days in their library. It belongs to the trainer
and reaches a client only as a copy.
_Avoid_: Template, workout plan (for a programme)

**Plan**:
What a client trains from: a set of training days and a schedule. It belongs to the
client, whether it was copied from a programme or built for them.
_Avoid_: Programme (for a client's plan)

**Custom plan**:
A plan a trainer builds for one client, without starting from a programme.
_Avoid_: Private programme, client programme

### Schedules

**Schedule**:
How a plan's days fall on the calendar: either Free choice or a Cycle.

**Free choice**:
A schedule in which the client picks which of the plan's days to train on each day.
_Avoid_: Free mode, flexible plan

**Cycle**:
A schedule of days in a fixed, repeating order, rest days included, laid out over a set
number of weeks from a start date.
_Avoid_: Circle, rotation, fixed schedule, weekly plan
