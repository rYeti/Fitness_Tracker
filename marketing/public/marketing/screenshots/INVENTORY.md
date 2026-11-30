# Screenshot inventory

Every file here is a photograph of the running app, taken by Playwright in
Chromium on 28 November 2026 (the `trainee/` set on 9 November, for the store
listing). Nothing is drawn or edited. Data is the seeded demo roster
(`capture/seed-trainer.mjs`: trainer Nina Brandt, six clients) and the store
accounts (`store/screenshots/seed-store.mjs`: Jonas in German, Alex in English).

The German console set (`de/console-*`) was recaptured on 30 November from a
fresh seed with the clock set back to **Saturday 28 November**, after the
console fixes of 28 November (German exercise names, "Kunden"). The seed lays
its data relative to "now" and the console counts "this week" from Monday, so
the day the seed and the capture run decides every number on screen: run on a
Monday, the same seed shows 0 % adherence and 0 sessions this week, and Tom's
28-day adherence moves from 34 % to 38 %. To reproduce these frames on any
day, run the API, the seed and the capture under libfaketime with the same
offset (`apt-get install faketime`; offset = days back to 28 Nov):

```bash
cd marketing/capture && ./reset-local.sh && pkill -f FitTracker.Api.dll
# restart the API exactly as reset-local.sh does, prefixed with:
#   FAKETIME=-2d LD_PRELOAD=/usr/lib/x86_64-linux-gnu/faketime/libfaketime.so.1
FAKETIME=-2d LD_PRELOAD=/usr/lib/x86_64-linux-gnu/faketime/libfaketime.so.1 \
  node --import 'data:text/javascript,delete process.env.LD_PRELOAD' seed-trainer.mjs
FAKETIME=-2d LD_PRELOAD=/usr/lib/x86_64-linux-gnu/faketime/libfaketime.so.1 LANG=de node capture.mjs console-desktop,console-mobile
```

Don't wrap `reset-local.sh` itself: its `su postgres` steps can't share
libfaketime's semaphore across users and fail; the seed's preload strips
`LD_PRELOAD` for the same `su` calls. An avatar's colour is a hash of the
client's id, so every reseed recolours the clients (Sophie happens to keep
teal): recapture a whole set from one seed, never single shots into an older set.

`de/` is the primary set; `en/` has the same files. German console data uses
German names (food, workouts, plan, two clients: Markus Hahn, Daniel Krüger);
English uses Marcus Hale and Daniel Ortiz.

| File | Size | Shows | Good for |
|---|---|---|---|
| `console-desktop/dashboard.png` | 4320 × 2700 | Trainer Console home: KPIs (6 active, 79% adherence, 19 sessions), "4 to review", roster tiles with adherence badges (Sophie 100%, Tom 35% red) | Roster overview, "who's slipping" |
| `console-desktop/roster-table.png` | 4320 × 2700 | Same roster as a table | Dense overview |
| `console-desktop/client-sophie.png` | 4320 × 2700 | Client detail: weekly check-in pre-filled (4 of 4 sessions, 1,644/1,743 kcal avg, 7 of 7 days protein on target, −0.4 kg), answers and note, Mark reviewed / Message | The check-in story |
| `console-desktop/client-sophie-2…4.png` | 4320 × 2700 | The same page scrolled: adherence 100%, 65.9 kg, −2.7 kg, plan, weight trend chart, empty measurements state | Progress over weeks |
| `console-desktop/client-tom.png` | 4320 × 2700 | Low-adherence client: 3 of 4, 34% adherence, "Waiting for Tom's answers", Message Tom | Contrast, intervention |
| `console-desktop/nutrition.png` | 4320 × 2700 | Nutrition pane: calorie ring 1586/1850, meals logged, training/rest-day targets, Send a template, tracked nutrients | Nutrition monitoring, rest-day targets |
| `console-desktop/session-review.png` | 4320 × 2700 | Session history (completed), per-set reps/weight/RPE | Verifying training, RPE |
| `console-desktop/builder.png` | 4320 × 2700 | Workout Builder: plan, day tabs, day editor | Programming |
| `console-desktop/programmes.png` | 4320 × 2700 | Programme library: "Upper / Lower Strength", Assign to clients, day editor | Build once, assign many |
| `console-desktop/check-ins.png` | 4320 × 2700 | Check-ins inbox: four "To review", two "Due" | Weekly review routine |
| `console-desktop/messages.png` | 4320 × 2700 | Conversation list, no messages yet (chat is end-to-end encrypted, so a seed can't write any) | Not used: empty |
| `console-desktop/invite.png` | 4320 × 2700 | Invite sheet: 6 of 30 clients, Create invite code | Onboarding a client |
| `console-mobile/dashboard.png` | 1170 × 2532 | Console on a phone: KPIs, review banner, first roster tiles | Coach on the go |
| `console-mobile/dashboard-roster.png` | 1170 × 2532 | Same, scrolled to the roster | — |
| `console-mobile/client-sophie.png` | 1170 × 2532 | Client detail with the check-in on a phone | Mobile check-in review |
| `console-mobile/client-sophie-2.png` | 1170 × 2532 | Same, scrolled to the check-in answers | Check-in template |
| `console-mobile/client-tom.png` | 1170 × 2532 | Tom: check-in waiting, 34 % adherence over 28 days | Warning signs |
| `console-mobile/invite.png` | 1170 × 2532 | Invite sheet: "6 von 30 Kunden", create invite code | Onboarding |
| `console-mobile/nutrition.png` | 1170 × 2532 | Nutrition: calorie ring, targets with a separate rest-day line | Rest-day targets |
| `console-mobile/nutrition-2.png` | 1170 × 2532 | Same, scrolled further | — |
| `console-mobile/programmes.png` | 1170 × 2532 | Programme library with one programme | Programme library |
| `console-mobile/session-review.png` | 1170 × 2532 | Session Review, session list | — |
| `console-mobile/session-detail.png` | 1170 × 2532 | Session Review, one session's sets (weight, reps, RPE) | Session review |
| `console-mobile/check-ins.png` | 1170 × 2532 | Check-ins inbox, six clients | Check-in template |
| `client/profile.png` | 1080 × 2280 | A coached client's settings: Your coach, Leave trainer | "Join your coach" |
| `trainee/plan.png` | 1080 × 2280 | Gym tab: cycle calendar, today's Upper A, Start workout | Planning |
| `trainee/workout.png` | 1080 × 2280 | Active workout: Bench Press, "Last time 80 kg × 8", inputs 82.5 × 8 | Progressive overload |
| `trainee/diary.png` | 1080 × 2280 | Food diary: 2086/2200 kcal, 176 g P / 232 g C / 40 g F | Calorie and macro tracking |
| `trainee/progress.png` | 1080 × 2280 | Progress, nutrition: 2115 kcal average, 5/7 days on target, calorie trend | Weekly view |
| `trainee/weight.png` | 1080 × 2280 | Weight: 84.6 kg, eight-week trend chart, log | Trend vs. fluctuation |
| `trainee/scanner.png` | 1080 × 2280 | Barcode scanner viewfinder (drawn product label via Chromium's fake camera; the scan is decoded for real) | Scan to log |
| `trainee/scanned.png` | 1080 × 2280 | Food details: Skyr 150 g, 96 kcal, 15 g protein | Exact nutrition |
| `trainee/search.png` | 1080 × 2280 | Food search: own foods + verified (BLS) results | Verified database |
| `trainee/food-*.png` | 1080 × 2280 | Food details for a verified (BLS) food at a portion: skyr, low-fat quark, cottage cheese 200 g, tuna 120 g, tofu 150 g, almonds 30 g (light theme, captured 29 Nov) | Protein snacks, calorie mistakes |
| `trainee/ex-*.png` | 1080 × 2280 | The exercise library searched to one exercise, with its how-to line (light) | The 4-day split, progression |
| `trainee/library.png` | 1080 × 2280 | Exercise library with categories, create custom | 873 exercises |

## Defects visible in these captures (in the app, not the capture)

- **The browser client never syncs** after sign-in: no `api/Sync/changes` request
  is sent; the run waits 30 s for the sync lease and gives up. A client's own
  screens in a browser stay empty (`docs/marketing/video-engine.md` §6).
  Rechecked on 30 November after the IndexedDB fix (W1) was merged: still so.
  In 60 s after sign-in the client sends `auth/login`, `TrainerClient/status`,
  `Avatar`, `chat/keys/me` and `CheckIn/current` and logs `[boot] … initial
  sync`, but no `Sync/changes`.
- ~~Session Review shows a client's exercise by its English name~~ and
  ~~"Klienten zuweisen"~~: fixed in the console on 28 November; the 30 November
  recapture shows "Rumänisches Kreuzheben", "Kniebeuge" and "Kunden zuweisen".
- Session Review now lists Unterkörper B's Romanian deadlift before the squat,
  the reverse of the old capture and of the programme's order; not checked
  whether that is the review's order or the seed's.
- The programme card reads "2 Tage · 4 Tage · 8 Wochen" (two different counts
  both called "Tage").
- Session Review's Volumen and Ø RPE tiles show "—" for a session whose sets
  all carry a weight and an RPE.
- **Console mobile KPI tiles are uneven heights** at 390 px (the adherence tile
  wraps its label to three lines).
- Nine German strings in `intl_de.arb` still say "Sie" (e.g. `pleaseEnterWorkoutName`)
  where the other 112 say "du".
- Already recorded in `store/screenshots/README.md`: the untranslated serving
  label ("1 serving (150 g)") in German.
