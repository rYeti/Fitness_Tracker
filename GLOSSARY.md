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

**Extend**:
Adding weeks to the end of a Cycle. The cycle carries on from where the calendar is, and days already scheduled stay as they are.
_Avoid_: Renew, restart, repeat

**Running out**:
A Cycle whose last scheduled session is within a week, or already behind us. Told to whoever owns the schedule: the trainer for a trainer's plan, the user for their own.
_Avoid_: Expiring, expired

### Exercises

**Demo**:
A trainer's own video showing how to perform one exercise, which their clients can watch while training.
_Avoid_: Exercise video, tutorial, clip

### Nutrition

**Training day**:
A day with a session in the user's current plan whose workout has at least one exercise, whether it was completed, skipped or not yet done.
_Avoid_: Workout day, gym day

**Rest day**:
Any day that isn't a training day, including a day with no session at all and a day whose only session has no exercises.
_Avoid_: Off day, recovery day

**Nutrition goals**:
The calories and, optionally, protein, carbs and fat a user sets for themselves, for every day or separately for training and rest days. They belong to the user and stay underneath while trainer targets are set.
_Avoid_: Targets (for the user's own), macro plan, calorie goal (for the whole set)

**Trainer targets**:
The nutrition a trainer sets for a client, for every day or separately for training and rest days. While set, they replace the client's own goals; the client's goals come back when they are cleared or the relationship ends.
_Avoid_: Trainer goals, coach goals

**Day's target**:
What a day's food is measured against: the trainer targets for that kind of day when set, otherwise the user's own goals for it.
_Avoid_: Effective goal, current goal
