# Video concepts

38 concepts, each tied to a feature that exists and a screen that was captured.
**The German set is the one in use**: 30 shorts in `marketing/src/info/reels.de.ts`,
rendered to `marketing/videos/de/`, all in the problem-first, no-narrator format
of `video-engine.md` §13–16. The first table below maps them to the concepts and
the formats the original brief asked for; each reel's full script (three hooks,
the problem pile, every step and its screen, the question and the upload text)
is its entry in `reels.de.ts`, which is the source of truth.

The English set, 17 videos in the older screen-recording format, is
`marketing/src/videos.ts` and renders to `out/videos/en/`; the "Rendered"
section further down is its concepts, in English. "Queued" lists the concepts
still waiting, most of them for a capture the app can't yet give.

## The German set (30)

| Reel | For | Category | Structure | Hook (hooks[0]) | What it shows (real screens) | Brief format it covers | From concept |
|---|---|---|---|---|---|---|---|
| `sonntag-checkins` | Coaches | Problem | POV → turn → one screen | POV: Sonntag, 20 Uhr. 17 Check-ins offen. | Check-ins inbox, pre-filled check-in | POV storytelling | R2, P1 |
| `chats-tabellen` | Coaches | Problem | Chaos → one place | Deine Kunden in 5 Chats und 3 Tabellen? | Roster, targets, sets, desktop | Problem vs. solution | R1, R3 |
| `stille-kuendigung` | Coaches | Problem | Warning signs | Er kündigt nicht. Er verschwindet. | Adherence, missing check-in, roster | Trainer-focused ad | P2 |
| `onboarding-schnell` | Coaches | Problem | Three steps | Onboarding ohne PDF, Formular und E-Mail | Invite, targets, programme | Before/after workflow | invite-in-60s |
| `ruhetag-ziele` | Coaches | Problem | Problem → two targets | Ruhetag, aber dein Kunde isst wie am Trainingstag? | Training/rest-day targets, ring | Nutrition education | E6 |
| `programm-bibliothek` | Coaches | Problem | Build once → assign many | Denselben Plan zum 10. Mal abtippen? | Programme library, assign | Feature micro ad | spreadsheet-coach |
| `trainingsrueckblick` | Coaches | Problem | Vague → every set | Kunde schreibt „lief gut". Und jetzt? | Session history, sets with RPE | Workout review | P4 |
| `konsole-funktionen` | Coaches | Product | Fast feature tour | Coaching in fünf verschiedenen Apps? | Six console screens, desktop | Fast-paced showcase | B2 |
| `montag-routine` | Coaches | Product | Time-stamped morning | Montag, 8 Uhr: wer hat letzte Woche trainiert? | KPIs, check-ins, red client, message | Before/after workflow; walkthrough | coach-day-in-life |
| `trainingstreue-ampel` | Coaches | Education | Rule → three tiers | Welchen Kunden schreibst du zuerst an? | Roster badges 100/88, 59, 34 % | Client management | adherence-myth |
| `ernaehrung-einblick` | Coaches | Product | Claim → what was logged | „Ich ess eh gesund." Wirklich? | Logged meals, ring, protein | Macro tracking (coach side) | — |
| `rpe-lesen` | Coaches | Education | Set by set | RPE 9 im Log. Und jetzt? | Three logged sets, RPE 7/8/9 | Workout education | E7 |
| `kundenakte` | Coaches | Product | One page | Wie läuft es bei Sophie wirklich? | Check-in, adherence, weight trend, plan | Client management demo | — |
| `kunden-limit` | Coaches | Promo | Fear → rules → reassurance | Mehr Kunden als dein Tarif? Niemand fliegt raus. | Seat count on the invite sheet | Direct promotion | seat-limit-honesty |
| `pro-fuer-kunden` | Coaches | Promo | Value stack | Dein Tarif gibt jedem Kunden Pro | Client's "Dein Coach", seat count | Direct promotion | pro-for-clients |
| `app-funktionen` | Users | Product | Fast feature tour | Training und Essen in einer App | Plan, workout, scan, diary, weight | Independent-user ad | B2 |
| `ober-unter-plan` | Users | Education | Plan, exercise by exercise | Kein Plan im Gym? Nimm den hier. | Exercise library | Workout education | cycle-plans |
| `protein-snacks` | Users | Education | Numbered list | 5 Snacks mit 20 g Protein und mehr | Five BLS food screens | Nutrition education | — |
| `protein-rechnung` | Users | Education | Myth → maths | Wie viel Protein brauchst du wirklich? | Weight, progress | Unexpected fact | E1 |
| `kalorien-fehler` | Users | Education | Three mistakes | Du zählst Kalorien und nichts passiert? | Scan, almonds, weekly view | Educational + product | E3 |
| `progression` | Users | Education | Week by week | Seit Monaten dasselbe Gewicht? | Library, "Letztes Mal" | Workout education | E5 |
| `waage-panik` | Users | Education | Panic → fact → trend | Waage höher als vorgestern? Kein Fett. | Weigh-in log, trend | Myth → reality | E4 |
| `abnehmen-tempo` | Users | Education | Rule of thumb, cited | Wie schnell solltest du abnehmen? | Weight trend | Unexpected fact | — |
| `makros-kcal` | Users | Education | 4, 4, 9 | Kalorien passen. Und die Makros? | Diary calories and macros | Macro tracking demo | — |
| `naehrwerte-quelle` | Users | Education | Question → source | Woher kommen die Kalorien in deiner App? | Verified search results, BLS food | Educational + product | E8 |
| `barcode-scan` | Users | Product | Pain → scan → logged | Kalorien schätzen? Scan den Barcode. | Scanner, result, log button | Feature micro ad | P3 |
| `uebungsbibliothek` | Users | Product | Question → library | Wie ging die Übung nochmal? | Library, search, how-to, own exercise | Feature micro ad | — |
| `training-loggen` | Users | Product | Walkthrough | Training loggen ohne Notizen-App | Plan, workout, last time, inputs | Actual app walkthrough | P5 |
| `ein-tag` | Users | Promo | Day in time stamps | Ein ganzer Fitness-Tag in einer App | Weight, scan, workout, diary | Premium/brand promotion | new-year-6-weeks (timeless) |
| `coach-oder-solo` | Both | Product | Two ways | Mit Coach oder allein: dieselbe App | Plan, diary, "Dein Coach", coach view | Brand awareness | B1 |

Mix: education 37 %, product 30 %, problem 23 %, promo 10 % (plan 40/30/20/10,
`creative-playbook.md` §5), printed by `npm run qa`.

Every concept answers the same fourteen questions. "Spoken hook" is for when a
voice-over or a creator reads it; the rendered versions are text-led, so they
work muted (`retention-framework.md` S1). "Retention" names the mechanism
holding each beat, from `research.md` §3.

Every info reel is education with the app inside it, so the 40/30/20/10 mix of
`creative-playbook.md` §5 now describes topics within reels rather than
separate videos.

---

## Rendered

### E1 · `protein-math` · How much protein do you actually need?
| | |
|---|---|
| Audience / pain | Independent lifters; protein targets online range from 0.8 g/kg to "1 g per pound" and nobody knows which to believe |
| Angle / structure | Question → one evidence-backed number → worked example → app |
| First frame | The question, already landing word by word, on the blueprint grid |
| Spoken hook | "How much protein do you actually need? One number from 49 studies." |
| On-screen hook | How much protein do you **actually** need? |
| Curiosity | A specific number is promised in the sub-line ("one number"), withheld for 3 s |
| Scenes → retention | Hook (gap) · counter 1.6 g/kg ticking up (reward anticipation, number lands with a hit) · 70 kg × 1.6 ≈ 112 g (makes it personal) · diary close-up (product proof) · 7-day protein tiles (second reveal) · CTA |
| Feature | Food diary macro totals; Progress nutrition tab |
| Payoff | The number, and how to hit it daily |
| CTA | Track protein without the maths · Free on Google Play |
| Duration | ~24.5 s, calm |
| Alt hooks | "You probably don't need 2 g per pound." · "The protein number most lifters get wrong" · "1.6. Remember that number." |

### E2 · `calorie-guess` · You're probably eating more than you think
| | |
|---|---|
| Audience / pain | Independent dieters who "eat clean" but don't lose weight |
| Angle / structure | Surprising fact → why → fix |
| First frame | "Guessing your calories? You're probably off." on black |
| Spoken hook | "If you're guessing your calories, you're probably off. Even people trying hard." |
| On-screen hook | Guessing your calories? You're probably **off.** |
| Curiosity | "By how much?", answered by the counter |
| Scenes → retention | Hook · 47% counter, cited with n = 10 (shock, honestly scoped) · scanner (pattern interrupt: a camera view) · nutrition card with highlight (exactness) · diary total · CTA |
| Feature | Barcode scanner → food details → diary |
| Payoff | "150 g of skyr: 96 kcal, 15 g protein. Exact." |
| CTA | Stop guessing. Start scanning. |
| Duration | ~18.6 s, steady |
| Alt hooks | "This 150 g yoghurt is how many calories?" · "Even careful dieters miss by this much" · "Your memory is not a food scale." |

### E3 · `three-tracking-mistakes` · 3 mistakes that make calorie tracking useless
| | |
|---|---|
| Audience / pain | People who track and see no change |
| Angle / structure | Numbered list, then one demo per fix |
| First frame | Headline with the diary peeking up from the bottom edge |
| Spoken hook | "Three mistakes that make calorie tracking useless. Number three is the big one." |
| On-screen hook | 3 mistakes that make calorie tracking **useless** |
| Curiosity | A list primes "is it me?" for each item; the viewer waits to see all three |
| Scenes → retention | Hook · list items light up one by one (progress through a known shape) · Fix #1 portion card · Fix #2 diary meals · Fix #3 week average + days on target, highlighted · CTA |
| Feature | Portion grams, meal categories with totals, 7-day average and days on target |
| Payoff | Judge the week, not the day |
| CTA | Track the week, not the day. |
| Duration | ~22 s, steady |
| Alt hooks | "Tracking calories but nothing changes?" · "Mistake #3 is the one everyone makes" · "You're tracking. So why isn't it working?" |

### E4 · `scale-panic` · One heavy morning isn't fat gain
| | |
|---|---|
| Audience / pain | Daily weighers spooked by fluctuations |
| Angle / structure | Myth → reality → demo |
| First frame | "Up half a kilo overnight? Read this first." |
| Spoken hook | "Up half a kilo overnight? Before you cut your calories, read this." |
| On-screen hook | Up half a kilo **overnight?** |
| Curiosity | Implied "it's not what you think" |
| Scenes → retention | Hook · "Water, salt, food in your gut" (relief) · "One weigh-in is noise, the trend is the signal" (memorable rule) · weight chart push-in (proof, labelled demo data) · CTA |
| Feature | Weight log with trend chart |
| Payoff | The rule: judge the line, not the dot |
| CTA | See the trend, not the panic. |
| Duration | ~19 s, calm |
| Alt hooks | "The scale lied to you this morning." · "Why your weight jumps for no reason" · "Don't cut calories because of Tuesday." |

### E5 · `progressive-overload` · Why you're not getting stronger
| | |
|---|---|
| Audience / pain | Gym-goers stuck on the same weights for months |
| Angle / structure | Question that exposes the problem → principle → demo |
| First frame | "What did you bench last Tuesday?" |
| Spoken hook | "What did you bench last Tuesday? If you don't know, that's why you're not getting stronger." |
| On-screen hook | What did you bench **last Tuesday?** |
| Curiosity | Personal test the viewer fails in their head |
| Scenes → retention | Hook · "Stronger = a bit more than last time" · "You can't beat a number you didn't write down" · "Last time 80 kg × 8" highlighted · today's 82.5 · CTA |
| Feature | Active workout: last session's numbers above each set |
| Payoff | Load 2.5 kg more; that's the whole trick |
| CTA | Beat last time, every time. |
| Duration | ~18.6 s, steady |
| Alt hooks | "Why you're not getting stronger" · "Same weights as last month?" · "Your memory says 'about the same'." |

### E6 · `rest-day-calories` · Rest days: same calories or fewer?
| | |
|---|---|
| Audience / pain | Coaches deciding whether to vary targets |
| Angle / structure | Coaching question → common option → how it looks in the console |
| First frame | "Coaches: same calories on rest days?" |
| Spoken hook | "Coaches, do your clients eat the same on rest days? Some of you set two targets." |
| On-screen hook | Coaches: same calories on **rest days?** |
| Curiosity | A question coaches disagree about |
| Scenes → retention | Hook · "Training days: more fuel / rest days: a little less" · targets card (1,850 / 1,600, demo client) · calorie ring · CTA |
| Feature | Trainer-set training-day and rest-day targets |
| Payoff | Both targets, and the client's app picks the right one |
| CTA | Targets that follow the training plan. |
| Duration | ~19.8 s, calm |
| Alt hooks | "Should clients eat less on rest days?" · "One target or two?" · "Rest-day calories: how coaches set them" |

### E7 · `rpe-explained` · What RPE 8 actually means
| | |
|---|---|
| Audience / pain | Lifters whose coach or programme uses RPE |
| Angle / structure | Definition → scale → where it shows up |
| First frame | "What does RPE 8 actually mean?" |
| Spoken hook | "Your programme says RPE 8. Here's what that actually means." |
| On-screen hook | What does **RPE 8** actually mean? |
| Curiosity | A term people nod along to without knowing |
| Scenes → retention | Hook · "how hard the set felt" · reps-in-reserve list (10/9/8) · session review set table (demo client) · CTA |
| Feature | Per-set RPE logging; Session Review in the console |
| Payoff | RPE 8 = two more reps in the tank |
| CTA | Train by feel, logged by numbers. |
| Duration | ~24.9 s, calm |
| Alt hooks | "Your coach says 'RPE 8'. Here's what that is." · "The number that makes sets honest" · "RPE in 20 seconds" |

### E8 · `bls-verified` · Woher die Nährwerte kommen (German only)
| | |
|---|---|
| Audience / pain | German food trackers who don't know where an app's nutrition values come from |
| Angle / structure | Question → source → demo |
| First frame | „Woher kommen die Nährwerte in deiner App?" |
| Spoken hook | „Woher kommen eigentlich die Nährwerte in deiner App? Eingetippt von irgendwem, oder nachgemessen?" |
| On-screen hook | **Woher** kommen die Nährwerte in deiner App? |
| Curiosity | A question most viewers have never asked about an app they use daily |
| Scenes → retention | Hook · „Von irgendwem eingetippt? Oder nachgemessen?" (a question, not a claim about competitors, §6 UWG) · counter 7.140 (number reveal) · verified search results with highlight · CTA |
| Feature | 7,140 foods with BLS values, verified badge in search |
| Payoff | The source has a name (BLS), and it's visible on each entry |
| CTA | Nährwerte, denen du trauen kannst. · Kostenlos bei Google Play |
| Duration | ~15 s, steady |
| Alt hooks | „Wer hat diese Kalorien eigentlich gemessen?" · „7.140 Lebensmittel. Alle nachgeprüft." · „Was ist der Bundeslebensmittelschlüssel?" |

### P1 · `checkin-autofill` · The check-in that fills itself in
| | |
|---|---|
| Audience / pain | Online coaches spending evenings collating client check-ins |
| Angle / structure | Premium SaaS reveal: claim → establish → four stat close-ups → answers |
| First frame | Claim on dark ember with the real check-in rising underneath |
| Spoken hook | "Your client's check-in, already filled in. Sessions, calories, macros, weight. You didn't type any of it." |
| On-screen hook | Your client's check-in, **already** filled in. |
| Curiosity | "How?", answered by "from what they logged" |
| Scenes → retention | Hook · browser push-in · 4 × 1.9 s stat cards (rapid novelty) · answers card · CTA |
| Feature | Weekly check-in with frozen figures (`docs/trainer-weekly-check-in.md`) |
| Payoff | Every number is already there; the client only answers questions |
| CTA | Review a week in seconds. · Trainer Console |
| Duration | ~19 s, steady |
| Alt hooks | "Stop asking clients 'how was your week?'" · "Check-ins without the copy-paste" · "This check-in took my client 30 seconds." |

### P2 · `roster-at-a-glance` · Who's slipping this week?
| | |
|---|---|
| Audience / pain | Coaches who notice drop-off too late |
| Angle / structure | Question → scan → find → act |
| First frame | "Which client is slipping? Find out in 3 seconds." |
| Spoken hook | "One of your clients is about to quit. Here's how you'd spot it in three seconds." |
| On-screen hook | Which client is **slipping?** |
| Curiosity | A visual search the viewer joins |
| Scenes → retention | Hook · roster push-in · Tom's 35% tile (the find) · his week · "Waiting for answers / Message Tom" · CTA |
| Feature | Roster adherence badges (colour + icon), client detail |
| Payoff | Found him, and the action is one tap away |
| CTA | Catch them before they ghost. |
| Duration | ~17.4 s, steady |
| Alt hooks | "One of these clients is about to quit." · "Spot the client who needs you" · "Red means call them today." |

### P3 · `scan-to-log` · Barcode to macros in two taps
| | |
|---|---|
| Audience / pain | People who quit tracking because typing food is tedious |
| Angle / structure | Fast feature showcase |
| First frame | "Logging food in 2 taps." on Forge Orange |
| Spoken hook | "Logging food in two taps. Watch." |
| On-screen hook | Logging food in **2 taps.** |
| Curiosity | A countable promise (tap 1, tap 2) |
| Scenes → retention | Hook · tilted phone on the scanner · nutrition card · diary · macro ring + bars (satisfying fill) · verified-foods list · CTA |
| Feature | Scanner, food details, diary, 7,140 verified foods |
| Payoff | Logged, with totals updating |
| CTA | Food logging that takes seconds. |
| Duration | ~17.8 s, punchy |
| Alt hooks | "Still typing in your food?" · "Point. Scan. Done." · "The fastest way to log a yoghurt" |

### P4 · `session-review` · Every set your client lifted
| | |
|---|---|
| Audience / pain | Coaches who can't verify training |
| Angle / structure | Claim → proof walkthrough |
| First frame | "'Yeah, I did the workout.' Did they?" |
| Spoken hook | "'Yeah, I did the workout.' Did they, though?" |
| On-screen hook | "Yeah, I did the workout." **Did they?** |
| Curiosity | Mild suspicion every coach recognises |
| Scenes → retention | Hook · session history push-in · set table close-up · client's phone logging · "No screenshots. No 'trust me'." · CTA |
| Feature | Session Review (done/skipped/missed, sets, weight, RPE) |
| Payoff | You see the sets, not the claim |
| CTA | Coach the sets, not the excuses. |
| Duration | ~17.6 s, steady |
| Alt hooks | "See every set your client actually lifted." · "Trust, but check the sets" · "Your client's last workout, set by set" |

### P5 · `gym-walkthrough` · A full gym session in ForgeForm
| | |
|---|---|
| Audience / pain | Lifters using a notes app or paper |
| Angle / structure | Actual app walkthrough, four numbered steps |
| First frame | Claim with the Gym calendar peeking in |
| Spoken hook | "Here's my whole gym session in one app. Four steps." |
| On-screen hook | Your whole gym session in **one app.** |
| Curiosity | Numbered steps |
| Scenes → retention | Hook · plan calendar · last-time card · exercise library · progress chart · CTA |
| Feature | Cycle plan, active workout, 873-exercise library, progress |
| Payoff | The month adds up on the chart |
| CTA | Plan it. Lift it. Log it. |
| Duration | ~17.4 s, steady |
| Alt hooks | "Plan, lift, track. 20 seconds." · "No more notes app at the gym" · "What my gym app actually does" |

### R1 · `whatsapp-chaos` · Still coaching through WhatsApp?
| | |
|---|---|
| Audience / pain | Coaches running clients through chat threads |
| Angle / structure | Before → after |
| First frame | "Still coaching 20 clients through WhatsApp?" |
| Spoken hook | "Still coaching twenty clients through WhatsApp? Scroll up to find last week's weigh-in…" |
| On-screen hook | Still coaching 20 clients through **WhatsApp?** |
| Curiosity | Recognition ("that's my Sunday") |
| Scenes → retention | Hook · chat bubbles stacking fast (illustration, labelled) · Before list strikes through → After console KPIs · "Message Tom" (chat stays, E2E encrypted) · CTA |
| Feature | Roster KPIs, chat next to client data |
| Payoff | One screen, every client, this week |
| CTA | Move your clients out of the group chat. |
| Duration | ~16 s, punchy |
| Alt hooks | "Your coaching business lives in a group chat." · "Scroll up to find last week's weigh-in…" · "20 clients. 20 chats. 0 overview." |

### R2 · `sunday-checkins-pov` · POV: Sunday night check-ins
| | |
|---|---|
| Audience / pain | Coaches whose weekend goes to admin |
| Angle / structure | POV → relatable chore → solution |
| First frame | "POV: it's Sunday night and check-ins are due." |
| Spoken hook | "POV: it's Sunday night, and twenty check-ins are due." |
| On-screen hook | POV: it's **Sunday night** and check-ins are due. |
| Curiosity | Identity ("this is me") |
| Scenes → retention | Hook · "Open chat. Find the numbers. Do the maths. ×20" · check-ins inbox · numbers already there · answers + mark reviewed · CTA |
| Feature | Check-ins inbox, pre-filled check-in |
| Payoff | Read, reply, mark reviewed. Next. |
| CTA | Get your Sunday back. |
| Duration | ~17.6 s, steady |
| Alt hooks | "Coaches, how long do your check-ins take?" · "Your weekend shouldn't be check-in admin" · "Check-ins: 20 clients, one inbox" |

### R3 · `spreadsheet-coach` · Your programme spreadsheet has 14 tabs
| | |
|---|---|
| Audience / pain | Coaches duplicating spreadsheets per client |
| Angle / structure | Pain list → build once → assign many → lands in client's app |
| First frame | "Copying one programme into 12 spreadsheets?" |
| Spoken hook | "Still copying the same programme into twelve spreadsheets?" |
| On-screen hook | Copying one programme into **12 spreadsheets?** |
| Curiosity | Implied better way |
| Scenes → retention | Hook · list (duplicate, rename, resend) · programme library · Assign to clients · client's calendar · CTA |
| Feature | Programme library with independent copies per client |
| Payoff | Build once, assign, it's in their calendar |
| CTA | Build once. Coach everyone. |
| Duration | ~22 s, steady |
| Alt hooks | "Your programmes live in 14 tabs." · "Build it once. Assign it to everyone." · "New client? Don't duplicate the sheet." |

### B1 · `two-ways-to-train` · Coach or train solo: same app
| | |
|---|---|
| Audience / pain | Both; positions the dual product |
| Angle / structure | Brand split screen |
| First frame | "Two ways to train. One app." on orange |
| Spoken hook | "Two ways to train, one app." |
| On-screen hook | Two ways to train. **One app.** |
| Curiosity | "Which one am I?" |
| Scenes → retention | Hook · solo vs coaching phones · "Your coach" in the client's settings · coach's mobile check-in · "Their app logs it. Your console shows it." · CTA |
| Feature | Trainee app, join-a-trainer, mobile console |
| Payoff | Same data, both sides |
| CTA | Same app. Same data. Your call. |
| Duration | ~18.6 s, steady |
| Alt hooks | "Got a coach? Or going solo?" · "Coach or no coach, same app" · "The app your coach can see into" |

### B2 · `one-app-everything` · Everything fitness, one app
| | |
|---|---|
| Audience / pain | Both; app-switching fatigue |
| Angle / structure | Fast montage |
| First frame | "Workouts. Food. Weight. Coach. One app." |
| Spoken hook | "Workouts, food, weight, your coach. One app." |
| On-screen hook | Workouts. Food. Weight. Coach. **One app.** |
| Curiosity | Rhythm: how many features in how few seconds |
| Scenes → retention | Hook · 7-shot montage at ~1.3 s each, labelled (novelty every beat) · "English or German. Phone or browser." · CTA |
| Feature | All the main surfaces |
| Payoff | The breadth, in 9 seconds |
| CTA | Everything you track. One place. |
| Duration | ~17.7 s, punchy |
| Alt hooks | "Delete 4 apps. Keep one." · "Everything you track, in one place" · "Plan. Lift. Scan. Eat. Weigh." |

---

## Queued

Each needs only a config entry unless "Needs" says otherwise. Made since, and so no longer listed: `seat-limit-honesty` (`kunden-limit`), `pro-for-clients` (`pro-fuer-kunden`, without the paywall capture), `adherence-myth` (`trainingstreue-ampel`), `coach-day-in-life` (`montag-routine`).

| id | Audience | Category | Hook (on screen) | Structure | Feature / screens | Payoff | Needs | Alt hooks |
|---|---|---|---|---|---|---|---|---|
| `fitnotes-import` | Independent | Product | Switching from FitNotes? Bring your history. | Pain → one step → proof | CSV import (Settings) | Years of sets come with you | Capture of the import screen | "Don't start your log from zero." · "Your old workouts, in a new app" · "Moving apps without losing PRs" |
| `meal-templates` | Both | Product | Eat the same breakfast? Log it in one tap. | Habit → template → done | Meal templates (diary) | One tap logs four foods | Capture of the template sheet | "Stop re-logging your oats." · "Your usual, saved" · "The 1-tap breakfast" |
| `invite-in-60s` | Trainers | Product | Invite a client in 60 seconds. | Countdown demo | Invite sheet → code → client joins (`console-desktop/invite.png`, `client/profile.png`) | Client is on the roster | — | "From DM to roster in a minute" · "One code. One client. Done." · "Onboarding without the PDF" |
| `e2e-chat` | Trainers | Education | Your client's health data in WhatsApp? Think again. | Risk → principle → product | E2E-encrypted chat (`docs/chat-encryption.md`) | Encrypted chat next to their data | Capture of a conversation (needs seeded chat; chat is encrypted client-side, so the seed must go through the app) | "Where do your clients' weigh-ins live?" · "GDPR and the group chat" · "Chat that the server can't read" |
| `body-measurements` | Independent | Education | The scale isn't moving. Your waist might be. | Myth → second metric → demo | Body measurements (Pro) | Waist trend beside weight | Capture of measurements chart | "When the scale lies, measure." · "Recomp in one chart" · "Waist down, weight flat?" |
| `progress-photos` | Both | Product | Progress photos your coach can actually see. | Problem → private album → coach view | Progress photos (free) | Shared only with an active coach | Seeded photos + capture | "Stop sending progress pics in chat." · "Your photos, your coach, nobody else" · "Side by side, month by month" |
| `demo-videos` | Trainers | Product | Film your cue once. Every client sees it. | Pain → upload → client view | Trainer exercise demo videos | Your own video on your exercise | Seeded video + capture | "Your form cues, in their app" · "Stop re-sending the same video" · "Your exercise library, your face" |
| `cycle-plans` | Independent | Education | Don't pick workouts. Run a cycle. | Decision fatigue → cycle → calendar | Cycle plan (`trainee/plan.png`) | The plan decides; you lift | — | "Mon/Tue/Thu/Fri, forever" · "Why a split beats 'what today?'" · "Upper/Lower, explained in 15 s" |
| `rest-timer` | Independent | Product | Scrolling between sets? There's a timer for that. | Relatable → feature | Auto-start rest timer (Settings) | Timer opens after each set | Capture of the timer | "Your rest is 3 minutes, not 9." · "Stop the between-set scroll" · "Rest like you mean it" |
| `new-year-6-weeks` | Both | Promo | Starting January 5: 6 weeks, logged. | Calendar anchor (Ladder-style, `competitor-analysis.md`) | Plan + diary + weight | A plan with an end date | Publish late December | "6 weeks from Monday" · "Your January, tracked" · "Day 1 is a Monday" |
