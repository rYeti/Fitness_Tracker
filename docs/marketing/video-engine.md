# The short-form video engine: how it was built, and what it taught

November 2026. This explains `marketing/`: a Remotion project that turns real
captures of ForgeForm into vertical marketing videos, German first. The
strategy behind it is in this folder's other documents (`research.md`,
`competitor-analysis.md`, `retention-framework.md`, `creative-playbook.md`,
`video-concepts.md`). This one is about the machine, the decisions that aren't
visible in its diff, and the mistakes that nothing but looking would have
caught.

## 1. What was needed

The brief was a repeatable way to make short videos that stop the scroll,
hold attention and show the real product, for two audiences (coaches and people
who train alone), on three platforms. Midway through, the owner added the
deciding constraint: **German mainly**. ForgeForm's first market is Germany,
the app ships in German, and its best data asset (7,140 foods with values from
the Bundeslebensmittelschlüssel) only matters to a German viewer.

Three things made this harder than "make some videos":

1. **The screens had to be real.** PRODUCT.md's first principle is that every
   claim maps to shipped behaviour, and `founder/facts.md` says there are no
   users, testers or testimonials yet. So nothing could be mocked up and no
   social proof could be shown. The only honest material is the app itself.
2. **The app is local-first.** A trainee screen reads a database on the device
   that a sync fills from the API. There is no screenshot without a running API
   holding plausible data, and no plausible data without going through the
   app's own endpoints (`store/screenshots/README.md` learned this first).
3. **Video has no compiler for taste.** A composition that type-checks can still
   open on a blank frame, show text too small to read on a phone, or put a
   caption under TikTok's buttons. Every one of those happened here, and only
   rendered frames revealed them.

## 2. The shape of the machine

```
 seed-trainer.mjs ──► local API (Postgres) ──► Flutter web bundle ──► capture.mjs (Playwright)
   trainer + 6 clients,       real endpoints          German locale          public/marketing/screenshots/de/…
   German names                                                                         │
                                                                                        ▼
 videos.de.ts (data) ──► Video.tsx (one composition) ──► render.mjs ──► out/videos/de/*.mp4
   hooks, scenes,          scene renderers,              qa.mjs checks the rules first
   captions, regions       camera, captions, audio       stills for human QA
                                                                                        │
                                                         analytics/performance.csv ◄────┘ (after posting)
                                                         analyze.mjs → next experiments
```

### Capturing: a seed that behaves like a roster

`capture/seed-trainer.mjs` registers a trainer and six clients and gives each a
different *shape* of behaviour: two on track, two slipping, one new, one who
stopped logging. Adherence, days of meals logged, calorie accuracy and weight
direction are parameters; the console then computes everything it shows
(adherence badges, check-in figures, days on target) from rows written through
the real endpoints. That's why the roster looks like a roster: Tom's red 35% is
the API's arithmetic, not a number typed into a mock.

Two shortcuts were taken, both local-only and both stated in the code. The
trainer's licence is raised to Pro with one SQL `UPDATE` (a Free plan has three
seats, the roster needs six; on a real account that's Stripe's job, and
`docs/trainer-licensing.md` forbids any code path that grants it). And every
seeded address is marked confirmed, so the console doesn't show its
confirm-your-email banner in every frame.

The seed is German by default because a food's or a workout's name is stored
once, in the language it was typed in. A German console over English rows
("Rolled oats" in a German meal list) would have shown a German viewer an app
that looks half-translated, which ForgeForm isn't.

`capture/capture.mjs` drives the bundle in Chromium and finds every control by
its accessible name, read from the app's own ARB files in the capture's
language. Flutter paints into a canvas, so the semantics tree is the only thing
Playwright can see (`docs/e2e-playwright.md`). The capture inherits the store
pipeline's hard-won tricks: typing until a field holds its value, tapping the
exact centre of the semantics placeholder under an Android user agent. It
adds three of its own:

- **The bundle's CSP blocked the local API.** Sign-in silently did nothing:
  `connect-src` names the production API, so the browser refused the request
  before it left. `e2e/tools/serve-web.mjs` already swaps in a local origin when
  `E2E_API_ORIGIN` is set; nothing failed loudly, so it took a request log to see.
- **Roster tiles aren't buttons in the semantics tree.** A grid tile is a
  `progressbar` whose label contains the client's name. `getByRole('button')`
  finds nothing; a label match does.
- **The desktop console is captured at 3×.** A 1440-wide console page shown
  across 1080 vertical pixels makes 14 px text about 10 px: unreadable. Close-up
  crops fix that only if the pixels are there, so the console is photographed at
  4320 × 2700.

### Composing: one composition, many videos

Every video is data (`src/videos.de.ts`, `src/videos.ts`): id, language, style,
tempo, music, three hooks, and a list of typed scenes. `Video.tsx` renders any
config; `Root.tsx` registers one composition per video, language and hook
variant (`de-protein-math`, `de-protein-math--h2`). A hook variant replaces only
the first line, so an A/B test compares one thing.

Captures are named without a language (`console-desktop/nutrition.png`) and
resolved into `de/` or `en/` at render time, so both languages share regions,
structure and code. The German copy is written, not translated: German hooks
are shorter in words and longer in letters, numbers use the decimal comma
(`useNumber` formats through `Intl` with the video's language), and the copy
says "du", like the app (112 of its strings do; nine leftover "Sie" strings are
a defect listed in the screenshot inventory).

A **camera** (`ScreenRecording.tsx`) zooms a full-screen capture toward one named
region of it (the first version moved a phone or browser mockup; §8 says why that went). Regions are fractions of the image, measured once on a 10%
grid overlay and named in `src/regions.ts`, so a video says
`focus: R.sessionsTile` rather than repeating coordinates.

### Checking: the rules a script can enforce

`docs/marketing/retention-framework.md` turned the research into rules.
`scripts/qa.mjs` compiles the configs with the esbuild Remotion already ships
and checks the mechanical ones before anything renders: the first scene is a
hook, every hook variant has nine words or fewer, a product video shows the app
within three seconds, captions don't exceed twelve words or ask for more than
4.5 words a second, no static scene runs past 4.6 s, the CTA is last and short,
videos are 15–35 s, every capture exists, and no two videos share a style *and*
a format. On its first run it failed eleven times; those failures were real
(statement scenes too fast to read, five videos under 15 seconds).

## 3. Mistakes nothing reported

These are the ones worth remembering, because the type checker, the build and
the render all said "success".

**A render that wrote nothing.** The first full render reported seventeen videos
"rendered in ~27 s" and produced no files. `renderMedia` in Remotion 4 takes
`outputLocation`; the script passed `output`, which `renderStill` uses. An
unknown property in a JavaScript options object is simply ignored, so the
frames were encoded into memory and dropped. The lesson isn't about Remotion:
a step that reports success without its artefact is unverified. Check for the
file, not the log line.

**Frame zero was blank.** The kinetic headline animated every word in from
opacity 0, so the first frame (the one that decides whether anyone stays) was
an empty background. The rule "frame 0 already shows the hook" was written down
before the component; the component broke it anyway, and only the contact sheet
showed it. The hook now starts its word animation ten frames *before* the scene,
so the words are already landing on frame 0.

**Readable on a monitor, unreadable on a phone.** The first check-in close-ups
cropped whole stat tiles. They looked fine in a 1440 px preview and were tiny
in the 9:16 frame. Crops are now tight around the number and its label, and the
card is sized to the band between the label and the caption, not to a fixed
top. The general rule: judge a vertical video at phone size, never in a desktop
preview.

**Layers that met only in motion.** The German chat illustration's last bubble
landed on the caption; the "After" card slid under it; a phone's camera push
covered its own label. None of these exist in any single component; they
appear when components share a frame. Labels are now drawn after the device,
on a solid chip, and the stacking layouts end above the caption band.

**Quiet, then clipped.** The first renders measured −22.4 LUFS integrated:
fine on headphones, nearly silent next to other videos once a platform
normalises to about −14 LUFS. The first fix overshot to −8.5 LUFS with peaks at
0 dBFS, which is audible distortion. Loudness is a measured property of the
mixed file, not of any one track's volume, so the render is checked with
`ffmpeg -af ebur128=peak=true`; the beds are now softly saturated at synthesis
and mixed at 0.48, which lands at −13.8 LUFS with 5 dB of peak headroom.

**A colour range nobody asked for.** `pixelFormat: 'yuv420p'` still produced
full-range `yuvj420p`, because JPEG frames carry full range into ffmpeg.
Rendering from PNG frames gives the standard limited range the platforms expect,
at about half the speed. Only `ffprobe` on the output showed it.

**An argument filter off by one.** `render.mjs de-checkin-autofill` re-rendered
everything: the parser skipped "the argument after `--lang`", and with no
`--lang` that was index 0. A filter that silently selects everything looks like
success until the run takes twenty minutes.

**Flaky order.** The German mobile capture photographed the dashboard instead of
the client: the previous shot had scrolled the roster, so the tap missed the
tile. Run alone, it worked. Shots that depend on scroll position now run before
the shot that scrolls.

## 4. Decisions, and what the alternatives would have cost

| Decision | Alternative | Why not |
|---|---|---|
| Target −14 LUFS, measured on the file | Trust track volumes | Volumes don't add up to loudness; only the mix can be measured |
| Capture the real app through a real API | Figma mock-ups, or editing screenshots | Breaks PRODUCT.md principle 1 and would drift from the app with every release |
| German data in a German seed | Translate captions over English screens | Shows a German viewer an English app |
| Videos as data, one composition | A hand-built composition per video | Thirty-five compositions to maintain; no shared rules; no clean A/B |
| Our own synthesised music (`make-audio.mjs`) | Stock or chart music | Licences, GEMA, platform muting; TikTok/Reels can still swap in a trending sound at upload |
| Look like a post (screen recordings, platform text boxes, hard cuts, no logo) | A brand look (mockups, designed backgrounds, logo end card) | Read as an ad and got swiped; see §8 |
| Text-led, no voice-over | AI voice | A synthetic voice in German reads as cheap; muted viewing is common (`research.md` §2) |
| Commit only the German MP4s | Commit both sets, or none | The container is temporary; English is reproducible with one command; ~70 MB is the line |
| QA script + stills + human checklist | Visual regression tests | Taste isn't assertable (`docs/testing-guidelines.md`: pixels are checked by looking) |

## 5. What the research could not do

`research.md` §0 says it plainly: no TikTok or Instagram account was connected
and video playback wasn't available, so the "50 videos watched" step was
replaced by published teardowns and platform documentation, every claim
labelled by evidence strength. The first task in the testing protocol
(`creative-playbook.md` §7) is the hour in TikTok's Creative Center that closes
that gap, logged into `analytics/swipe-file.csv`. Likewise, no performance
numbers exist: `analytics/performance.csv` is empty on purpose, and
`analyze.mjs` refuses to name a winner below three posts with 1,000+ views.

## 6. An app defect found on the way

**The browser client never syncs.** Signed in as a coached client in Chromium,
the app sends no `api/Sync/changes` request at all. The boot timeline shows the
initial sync finishing about 30 seconds after the status answer, which is
exactly `SyncLease.run`'s wait: `_tryAcquire` never returns true, and
`ForegroundPull` swallows the null as "try later". Settings → Sync now does the
same. The store screenshots of 9 November had working browser sync, and the
SQLCipher change (`docs/device-encryption-and-pinning.md`) landed after that
date, so that is the first place to look. It matters beyond marketing:
`docs/iphone-web-app.md` makes the web app the only ForgeForm for iPhone users.
Not fixed here (out of this change's scope, and the owner writes the app's
code), but reproduced with `LOGNET=1 node capture/capture.mjs client`.

## 7. The lesson that outlives this change

Most of what went wrong here was invisible to every automated check and
obvious within a second of looking at a frame. A pipeline that produces visual
or audible artefacts needs a step where a person (or a contact sheet) looks at
the artefact itself, and that step belongs *before* the expensive render, not
after the upload. Write the rules down first (`retention-framework.md`),
enforce the mechanical half in code (`qa.mjs`), and make the other half cheap
to inspect (`npm run stills`). Then believe the frames over the logs.

## 8. From an ad to a post

The first renders passed every rule in `retention-framework.md` and still failed
the one test that matters, which no rule had named. The owner watched them and
said they read like software ads (brand mark, logo end card), not like posts from
someone you'd follow.

Look at what the first version was made of: a 3D phone mockup and a browser
frame with the URL bar, six designed backgrounds with drifting orange glows,
headlines that animated in word by word, whooshes on every cut and an impact hit
on every number, a pill reading "TRAINER CONSOLE", and an end card with the app
icon, the wordmark and "Kostenlos bei Google Play". Each of those is a reasonable
motion-design choice. Together they are the visual signature of an ad, and people
on TikTok and Reels have learned to swipe that signature before reading a word.
An ad also earns no follow: nobody follows a commercial.

What a person's post looks like, and what the engine now does:

- **The screen is the video.** Creators screen-record and post the recording
  full-screen, then zoom in with their editor. `ScreenRecording` fills the frame
  with the capture and pushes toward the focus region; a desktop capture starts
  as a vertical slice of the console (about a third of its width), so a focus
  region for a desktop scene is at most ~0.33 wide (`regions.ts` says so).
- **Text is the platform's.** A white box per line for the main line, a dark box
  for captions and labels (readable over the light console), white text with a
  black outline for small lines over blurred footage. It appears whole, like a
  sticker, fully opaque on its first frame, so frame 0 still carries the hook.
- **Hard cuts and a soft pop**, not transitions and whooshes. The bed is quiet
  enough to be replaced by a trending sound at upload.
- **An ending that is someone talking**: a question ("Wie macht ihr das: ein Ziel
  oder zwei?"), a save prompt, a send prompt, plus one plain mention ("App:
  ForgeForm"). The link, the store and the hashtags move to where creators put
  them, the upload description (`post` in each config, written as `<id>.txt`
  next to the MP4).
- **A voice.** Advice says "du"; product videos are the founder showing what he
  built ("Hab ich für meine App gebaut"). That voice speaks for a real person, so
  those lines are drafts for him to confirm; and nothing pretends to be a coach
  with clients or a user with results, because that would be an invented persona
  making claims nobody can back.

Two things went wrong on the way and are worth knowing. **`-webkit-text-stroke`
with `paint-order` renders the outline over the letters in Chromium**, so the
first outlined captions came out hollow and garbled; the outline is now sixteen
offset shadows (`outline()` in `NativeText.tsx`). And **regions measured on
thumbnails were a card's height off**: the red circle in progressive-overload
sat above the card it pointed at. Regions are now checked by drawing them onto
the full-size capture.

The general lesson: a rulebook catches what it names. "Hook in frame 0" and
"CTA under 3.5 s" were all satisfied by a video nobody would follow. The rules
describe mechanics; whether something reads as a post or an ad is a judgement
about the whole, and the only instrument for it is a person watching it the way
the audience will. `retention-framework.md` now has rules B6 and P3 for the
parts of that judgement that can be named; the rest stays on the human
checklist.


## 9. From a post to an explainer: the info reels

§8 fixed the look and not the substance. The owner's next verdict on the
native-look set was that it "still seems more like a promo for a corporate, not
something a user would like", and he sent a reel that worked on him: an
information reel from a trading-card-game account, where a narrator walks
through combos chapter by chapter and the content builds up on screen as he
speaks. What made it work had nothing to do with card games:

- **It gives something away.** The viewer leaves with a usable list (combos
  there; a check-in template, three warning signs, an onboarding order here).
  The app is a tool that appears inside the lesson, not the subject of it.
- **It is narrated.** Every beat lands with a spoken line, so the video is
  timed by speech, not by a designer's tempo table.
- **It builds.** A chapter starts empty and fills row by row, so the screen at
  any moment is the sum of what has been said.

So the German set is now info reels (`marketing/src/info/`), and the first six
are for coaches, because the owner asked for the trainer side first:
`checkin-vorlage`, `warnsignale`, `onboarding`, `ruhetag-ziele`,
`programm-bibliothek`, `trainingsrueckblick`. The five solo-user reels already
written (`ober-unter-plan`, `protein-snacks`, `protein-rechnung`,
`kalorien-fehler`, `progression`) are the next round.

### How a reel is made

A reel is data (`reels.de.ts`, type in `types.ts`): an intro (topic word, tag,
spoken line), hook variants, chapters of steps, an outro (a question and an
optional comment keyword) and the upload description. A **step** is one spoken
line (`vo`) plus whatever lands with it: a row (an exercise with its dose, a
food with its protein, a number), a line with marked words, a muted note
(a source), a stamp, or a phone showing the app.

Time comes from the voice. `scripts/make-voice.mjs` writes one MP3 per line to
`public/voice/<key>.mp3`, where the key is an FNV hash of language and text, and
records each file's length in `src/info/voice-manifest.json`; `timeline.ts`
turns those lengths into beats. Two consequences are deliberate. A line that
appears in two reels or two hook variants is one file. And a recording replaces
the placeholder by being saved under the same name: the voice now is Piper with
the CC0 Thorsten (low) German model, audibly synthetic, and
`marketing/voice/SCRIPT.de.md` lists every file with its line so a person can
record the set and the timing will follow the recording without touching code.
Change a line's text and it gets a new key, so a stale recording can never be
played under new words.

`qa.mjs` checks the parts a script can check: hooks of nine words or fewer, a
length of 15–60 s, every line voiced, no more than four items and five steps in
a chapter, every capture present, no store wording in the ending, and every
food's kcal and protein recomputed from the BLS entry the app itself ships
(`fittnes_tracker/assets/data/verified_foods_de.json`, matched by `bls` code).

### Three looks that were wrong first

The first info version copied the reference too closely: framed cards, a
glowing circle behind them, a card-game layout. The owner: "a bit too close to
the reference. The reference is a trading card game; my app is for fitness",
"as well as the background with the circle". The fix was to ask what a fitness
explainer is made of: a **training log**. A chapter is a page of a log, its
rows are exercises with sets × reps and foods with grams and protein, a line
underneath is the coach's note, and the background is a plain dark gradient.

The second fault was in the app moments. Desktop console crops, mobile console
crops and trainee captures each appeared at their own size and shape, cropped to
the region the line talked about, with a caption naming the screen. Seen in
sequence they did not read as one product, and a crop of a white panel did not
read as an app at all: "the screens don't really show that the promotion is for
an app, not really consistent." Now every app moment is the same object, a
`Phone`:

- one bezel and one screen proportion (1 : 2.08) for every capture, which is
  why the coach reels moved from the desktop console to the console's phone
  layout (`console-mobile/`, regions in `M` in `regions.ts`);
- the screen scrolls to the region the line is about, as a person scrolls,
  and an orange outline lands on it, so the region still focuses the eye
  without cropping the app away;
- under it, always, the app icon and its name, "ForgeForm · Trainer-Konsole"
  (or "ForgeForm" for the trainee app), worded as the German app words it.

The phone takes whatever height its chapter leaves (`flex: 1`, with the
screen's width from `aspect-ratio`), so every position is a fraction of the
capture rather than a pixel count. That matters more than it looks: in pixel
terms the scroll target and the outline depended on the phone's height, and the
first version hard-coded two heights by guessing how many items a chapter had.

### The same console at a desk

A coach who sees the console only on a phone would not guess it runs in a
browser, and the browser is where most coaches work (CLAUDE.md, "Web
support"). So every coach reel ends with one chapter, "Auch am Rechner / Im
Browser", that shows the screen the reel was about as a desktop capture in a
browser window (`Browser` in `InfoReelView.tsx`, chosen for any
`console-desktop/` capture; the chapter is `desk()` in `reels.de.ts`). It is
one spoken line shared by all six reels, so it is one voice file.

The window keeps the rule of the phone: one object, one treatment. It has a
plain title bar with the real address, `app.forgeform.de`, and the label
"ForgeForm · Trainer-Konsole im Browser" under it. It appears whole first,
because a cropped desktop screen reads as a slide, not as a website, and then
zooms toward the region as a person presses Ctrl +; only the page zooms, the
address bar stays, so the viewer never loses where they are. A desktop
capture is 1440 CSS pixels wide in an 890-pixel window, so text is unreadable
until the zoom; the zoom is capped so the focus ends at about three quarters
of the window's width. The lock in the address bar is a drawn SVG, not an
emoji: headless Chromium has no emoji font and would draw a box.

"Am Rechner" and not "als Desktop-App": the console's desktop app is the
browser install (`docs/web-hosting-dokploy.md` §12), and the reel claims only
what a coach can do today.

### What the format must not do

The narrator says "du" to the viewer and never "ich, als Coach": there is no
coach behind this account and inventing one would be an invented persona making
claims (§8). Every figure on a console screen is the seed's. The first renders said
"Demodaten" aloud and on screen; the owner dropped that (it cost a beat in
every reel and told the viewer nothing they needed), so the rule is now the
narrower one that matters: a demo figure is never presented as a real
client's result, and nobody on screen is called a real client; the studied numbers (the protein per kilogram,
the 7 × average of two targets) are arithmetic the post spells out. A comment
keyword in the outro ("Kommentiere CHECK-IN") promises a reply, so it is used
only once reply automation exists, or the owner answers by hand.

### The lesson

Twice now the owner's eye caught what no rule had named: first the ad
signature, then the corporate tone and the mismatched screens. Both times the
fix was to find the genre the video was pretending to belong to (a creator's
post, then an explainer with a training log) and copy what that genre is made
of, rather than to tune the old thing. And consistency is a property of the
sequence, not of a frame: each crop looked fine alone, and only watched one
after another did they stop reading as one app. Stills are now reviewed as a
contact sheet across reels for exactly that reason.

## 10. From a training log to someone's notes

The training-log reels of §9, phone frame and browser window included, still
read as "too corporate". When the owner said it a second time, two mockups of
the same moment were made and shown to him before anything was rebuilt: a
full-screen screen recording with the platform's text boxes, and a Notes-app
list typed line by line. He picked both together, and that is the look now.

It is worth naming what made the §9 version corporate, because none of it was
wrong on its own: a brand accent on every heading, number and outline; a
condensed poster face in capitals; numbered "Teil / Schritt" headings like a
slide deck; a device mockup with a drop shadow; and the app's icon and name
under every screen. Each is a reasonable design decision. Together they are
what a company's video looks like, made by someone choosing a palette, and a
viewer reads that before reading a word. A person's post is made of what is on
their phone.

So a reel is now two things, cut between hard:

- **The note.** A white Notes page ("‹ Notizen", the date, "Fertig"; its amber
  is the Notes app's, not ours). The reel's title is typed first, then each
  chapter adds a list item ("1. Einladen" when its heading carries a number,
  a bullet otherwise) and each step types its line under it: a line keeps its
  marked words as bold, a number becomes "Label: value", the takeaway gets a
  highlighter. The page scrolls to keep the newest line in view, above the
  bottom safe zone where the platform's own buttons and caption sit.
- **The recording.** Whenever a step shows the app, the video cuts to it full
  screen: the phone capture fills the frame (slightly zoomed, as a recording
  is never pixel-exact), scrolls to the region the line is about, and a tap
  ripple lands on it. A black text box at the top says what this is ("1.
  Einladen"), and subtitles of the narration run a few words at a time,
  moved to the upper half when the region sits low on the screen. The desktop
  console keeps its browser window, now on a dark desk colour, under the box
  "Geht auch am Rechner, im Browser".

The hook and the closing question are black text boxes over the note, as a
creator adds text to a screen recording of their notes. Nothing else carries a
mark: no handle, no progress bar, no logo. The app is recognisable because the
recording *is* the app.

The data did not change. `reels.de.ts` still describes chapters and steps;
only `InfoReelView.tsx` draws them differently, which is why this was a
one-file rebuild. The fonts are Inter (close to what a phone's notes and the
platforms' captions use), and Anton is gone.

**The lesson.** Three rounds in a row fixed what the owner named and kept what
he hadn't: the ad signature went and the brand palette stayed; the TCG cards
went and the poster headings stayed. "Corporate" was never one element; it was
every element having been designed. Asking with two images cost one message
and settled in one answer what three full renders had not.

### The set as it stands

Thirteen German reels, all in this look:

| Reel | For | What it is |
|---|---|---|
| `konsole-funktionen` | coaches | The console's six main functions: roster, check-ins, nutrition targets, session review, programmes, invite link, then the browser |
| `checkin-vorlage`, `warnsignale`, `onboarding`, `ruhetag-ziele`, `programm-bibliothek`, `trainingsrueckblick` | coaches | A lesson each, with the console inside it |
| `app-funktionen` | users | The app's five main functions: plan, sets with last time, barcode scanner, food diary, weight trend |
| `ober-unter-plan`, `protein-snacks`, `protein-rechnung`, `kalorien-fehler`, `progression` | users | A lesson each, with the app inside it |

The two `-funktionen` reels are the feature showcases the owner asked for: the
same Notes list, but each list item is a function and each one cuts straight to
its screen, so the app is on screen for most of the reel. They are `product`
reels; the rest are `education`. The chat is not in the console reel because
the seeded trainer has no conversation worth showing.

### The app in every chapter

The first Notes renders put the lesson on the note and the app on one step in
three, so a reel like `protein-snacks` was 35 seconds of a white page and four
of the app. The owner: "you are focusing too much on the notes screens … there
is nothing of the app". The note was meant to carry the lesson; it ended up
being the video.

Now the app is the backdrop of every chapter that has a screen, and every
chapter has one:

- A step can name the screen behind it (`screen` in `types.ts`). A step without
  one shows the nearest screen in its chapter, earlier first, and the recording
  keeps running from where it was, so three lines in a row play over one
  continuous screen instead of jumping back each beat.
- The step's line is a white box over the recording (the takeaway on the
  highlighter), and the subtitles appear only where a step has no line, so
  there is never more than one block of words over the app.
- The note is left with the opening title and the closing recap.

That meant capturing the screens the lessons are about. The browser client
still doesn't sync, so the new `trainee` capture group photographs only what
the app holds itself: a verified food's details at the portion the reel names
(the Food tab, search, the BLS entry, the amount typed in), and the exercise
library searched to the exercise the plan names. Two things changed in the
reels because the app said so. The exercises are named as the library names
them (vorgebeugtes Rudern, Breiter Latzug, Split-Kniebeuge), since there is no
"Latziehen" or "Bulgarische Kniebeuge" to show. And over a food's own screen
the line only names it ("Skyr, 200 g"): the app rounds 20.7 g of protein to
20 g, so the narration says what the screen says, and the decimal figures stay
in the data, where `qa.mjs` checks them against the BLS file. `protein-rechnung`
now works the example with the weight on its own screen (84,6 kg × 1,6 ≈ 135 g)
instead of a 70 kg nobody can see.

Two capture lessons: the Food tab's add buttons sit below a 760 px phone's
fold and a mouse wheel doesn't scroll a touch page, so the capture opens the
search on a tall viewport and shrinks it back; and the library's search box
re-renders while it filters, so it is typed into once and never read back.

## 11. Back toward the reference, on purpose this time

The Notes-and-recordings reels showed the app and were still "not engaging
enough, especially compared with the TCG video … we went too far to the other
side". Fair: each round had removed whatever the owner named (the ad
signature, the corporate palette, the card look, the notes) and in doing so
had also removed the things that made the reference work, because nobody had
written down what those were. So this time the reference was taken apart
frame by frame before anything was built, and the mechanics were separated
from its subject.

| What the reference does | Why it holds attention | What the reel does |
|---|---|---|
| Saturated blue background with drifting petals | The frame is never still, even while a line is being read | A saturated gradient in the subject's colour (green for food and the app, red for training, blue for coaches), slow light rays from above, rising particles |
| The product (cards) shown big from frame 0, three fanned out | The first frame already shows what this is about | Three real app screens fanned out under the title |
| "COMBO #1" with the key number in a yellow pill, always on top | You always know where you are and what matters | The chapter's heading with its tag in a yellow pill |
| Cards added left to right with a line between them | Each beat adds something you can see | Each app screen the chapter shows flies in big and settles into a row, joined by a yellow line |
| Lines below in caps with coloured keywords | The eye reads the number first | The same: `{y:}` yellow, `{g:}` green, `{r:}` red, `{b:}` blue |
| A punchline badge per combo ("3 BODIES!") | Each part ends on a payoff | The callout as a yellow-bordered badge, with a ding and a small shake |
| Petal swish between combos, dashes counting 1 of 3 | A clear cut and a reason to stay for the next one | A light swish and a whoosh at each part, dashes counting the parts |

What it does *not* copy is the subject's dress: no card-game frames, no
compass circle, no petals, and the "cards" are real screens of the app, never
drawn. That line is where the earlier "too close to the reference" verdict
was; this sits on the mechanics side of it.

The data did not change again. The view is one file (`InfoReelView.tsx`); the
step's `screen` from §10 is what fills the card row; a food item's `says` is
the protein exactly as the app's screen shows it, because the app rounds
differently from the BLS figures `qa.mjs` checks (23.3 g shows as 24 g; worth
a look in the app). The sound effects (`whoosh`, `ding`) are synthesised by
`make-audio.mjs` like the rest.

**The lesson.** Feedback names a symptom; it rarely names the mechanism. Three
rounds removed symptoms and threw out mechanisms with them. Writing the table
above first, what each element of the reference *does* rather than what it
*is*, is what made it possible to keep the engagement and drop the costume.

## 12. Our own look: in the app, with a barbell

§11 was rendered, and the owner's verdict was immediate: "too much of a copy
instead of just referring". It was. The table in §11 listed the reference's
mechanics, and then the build reproduced its *grammar* as well: the header
with a yellow pill, three cards fanned out, cards in a row joined by a line, a
yellow-bordered badge, dashes, and for the coach reels even the same deep
blue. Mechanics are what an element does; grammar is how the reference
happens to do it. Copy the grammar and you have the reference with different
pictures.

So two looks of our own were mocked up as stills, built only from the app and
from fitness, and the owner chose one with a piece of the other:

- **The stage is the app.** The real screen fills the frame, dimmed, and keeps
  pushing in slowly. Every word sits on the dimmed screen, so it is always
  readable, and the app is always the picture.
- **The row that matters lights up.** The step's focus region is drawn again
  at full brightness with a white outline and an orange glow, so the eye goes
  where the narration is.
- **Its number lifts out.** For a step with a number (a food's protein as the
  app shows it, a stat, an exercise's sets × reps), a white card ringed in
  Forge Orange springs out of the row, tilted, with a dashed line back to
  where the number sits in the app.
- **The part is a set.** The chip at the top is the app's own orange circle
  ("Funktion 2", "Snack 2") with "von 6" and the part's name beside it.
- **Progress is a barbell.** One plate per part on each side; each part slides
  its plate on with a clank. The outro shows the bar fully loaded.
- **The payoff** is the punchline on an orange slab with a ding.

Every colour is the app's (charcoal, Forge Orange, white) and the font is its
Montserrat. The desktop console keeps its browser window on a dark desk. The
food rows the cards point at needed regions per food (`protein1`–`protein3` in
`regions.ts`), because a food's name takes one to three lines and pushes the
row down; a region measured on one food was a row off on the next.

**The lesson**, added to §11's: separate what an element does from how the
reference does it, and then build the "how" from your own material. A
reference tells you the effect you want; the moment its shapes appear in your
frame, you are copying.

## 13. Coaches don't watch lessons: problem first, no narrator

The owner's next verdict was not about the look at all: "still not engaging
enough to gain users, especially PTs." He was right, and the reason sits in
the scripts, not the frames. Every coach reel so far was a *lesson*: "three
warning signs", "onboarding in four steps". A coach scrolling at night is not
looking for a course; they stop for their own situation. And every reel spoke
with a synthetic voice, which a viewer places as "advert" within a second, no
matter what is on screen. The research had both answers already (§F13 POV,
§F15 chaos versus one screen, and §6's coach pains: check-ins as the biggest
admin drain, the WhatsApp-and-spreadsheet breaking point at 10–20 clients); the
reels just hadn't used them.

So the owner was asked two things, and chose: **no voice**, and **all four
pains** he recognised from trainers (Sunday check-ins, chats and spreadsheets,
clients going quiet, slow onboarding). That gave four new reels, 19–23 seconds
each, built the same way:

| Beat | Seconds | What happens |
|---|---|---|
| Problem | ~3 | The hook as the coach's own moment ("POV: Sonntag, 20 Uhr. 17 Check-ins offen."), over a pile of messages, files and forms that keeps growing, with a badge count climbing and the pile shaking |
| Turn | ~1.5 | The pile falls away; "Oder so:" lands on an orange slab with a clank |
| Proof | ~12 | The in-app look of §12: the real console, the row that matters lit, the number lifting out, one line per beat |
| Payoff | ~2 | The punchline on the orange slab ("Du liest nur noch.") |
| Close | ~2 | A question in the coach's words ("Wie lange sitzt du sonntags an Check-ins?") |

A reel marked `silent` has no narration at all: each line stays up as long as
it takes to read (`readSeconds` in `timeline.ts`: about 3.2 words a second,
never under 1.5 s), a step with no `line` shows its `vo` as the caption, the
bed is louder because it *is* the sound (it is meant to be replaced by a
trending sound at upload), and every beat has a pop. `make-voice.mjs` skips
silent reels and `qa.mjs` doesn't ask them for audio.

The pile in the opening is deliberately nobody's interface: plain light cards
with an initial, never a messenger's green or a spreadsheet's grid. Imitating
another product's screen would be a claim about that product; the cards only
describe the coach's week. The numbers in it ("17 Check-ins", "vor 12 Tagen")
are the scenario of a POV, not a figure about ForgeForm or its users, and the
proof that follows is the real console over the seeded demo roster.

One readability fix came with it and applies to every reel: a caption now sits
on a dark backing, because a white line could land on the lit (bright) row of
a light console screen and vanish.

**The lesson.** Six rounds of look changed little because the brief was
answered with design when it was a question of *what the viewer recognises in
the first second*. For a business audience that is their own problem, in their
own words, before any product. The look decides whether they stay; the first
line decides whether they stop.

## 14. No music in the file

The beds from `make-audio.mjs` (a synthesised four-chord loop under every reel)
were meant to be neutral and licence-free. The owner heard them as what they
were: "generic corporate marketing music slop". A bed that belongs to no
artist and no trend is exactly the sound of a stock advert, and it worked
against the post-not-ad rule from the first second.

There is a second reason not to replace it with a better track. TikTok and
Instagram each have their own sound libraries, licensed for use in posts, and
reach on both is tied to the sound a post uses; a track baked into the file
can't be swapped there and plays underneath whatever the poster picks. So the
German reels now carry no music at all: only their own effects (the pop as a
line lands, the clank of a part, the ding of a punchline, the whoosh of a cut)
and, in the narrated reels, the voice. The sound is chosen at upload, in the
app, and the upload description doesn't need to say so.

`make-audio.mjs` still writes the beds, because the older English set
(`src/Video.tsx`) uses them; the German info reels no longer read them.

## 15. The whole German set, made for TikTok

The four problem-first coach reels of §13 were the format; the owner asked for
"the rest of the shorts mainly for TikTok too". So every German reel now works
the same way: no narrator, the viewer's own problem in the first second (as the
hook over a pile of plain cards), the turn, the app solving it, a payoff and a
question, in 18–25 seconds. TikTok rewards a reel watched to the end and
watched again; at this length both are realistic, where the 35–54 second
narrated lessons asked a stranger for nearly a minute.

| Reel | Audience | The problem it opens on |
|---|---|---|
| `sonntag-checkins` | coaches | Sunday evening, 17 check-ins open |
| `chats-tabellen` | coaches | clients spread over chats, sheets and forms |
| `stille-kuendigung` | coaches | a client who doesn't quit, just disappears |
| `onboarding-schnell` | coaches | onboarding by PDF, form and email |
| `ruhetag-ziele` | coaches | a client eating like a training day on a rest day |
| `programm-bibliothek` | coaches | typing the same plan for the tenth time |
| `trainingsrueckblick` | coaches | "lief gut" and nothing else |
| `konsole-funktionen` | coaches | coaching in five different apps (the feature tour) |
| `app-funktionen` | users | three fitness apps for one person (the feature tour) |
| `ober-unter-plan` | users | standing in the gym without a plan |
| `protein-snacks` | users | snacks that never get you to your protein |
| `protein-rechnung` | users | the "2 g per kilo, minimum!" advice |
| `kalorien-fehler` | users | counting calories and nothing happens |
| `progression` | users | the same weight on the bar for months |

Three narrated coach lessons were dropped rather than converted:
`checkin-vorlage`, `warnsignale` and `onboarding` told the same stories as
`sonntag-checkins`, `stille-kuendigung` and `onboarding-schnell`, and two reels
about one problem on one account split its viewers. They remain in the git
history.

Each reel's facts survive the cut where the viewer can check them: the snack
values are the app's own food screens, the protein maths uses the weight on the
app's weight screen and names its study, and the exercises are the library's.
The narration voice (`make-voice.mjs`, `voice/`) is still there for any reel
that is not `silent`; none of the German set uses it now.

One thing went wrong on the way, and the owner heard it: "we still have
shorts with the generic generated voice". The view played a line's recording
whenever the manifest held a file for that line's text, and it never asked
whether the reel was silent. The manifest still held every line of the old
narrated reels, and several captions of the new shorts were word for word the
lines they replaced ("Welche Funktion fehlt dir noch?"), so their old
recordings came back on their own, a line here and there. Nothing failed: QA
doesn't ask a silent reel for audio, and a stray file is exactly what it would
never look for. Now `silent` is checked where the audio is chosen, the manifest
was rebuilt from the (no longer existing) narrated reels, and the 190 voice
files went with it. The lesson is the one §10 already named in another form: a
lookup keyed by content (here, the text of a line) answers for any reel that
happens to share the content, so the decision whether to use the answer
belongs to the reel, not to the lookup.


## 16. A voice, music and sound engine that cannot ship a guess

The owner asked for the sound half of the engine: German voice-over from
ElevenLabs in three named voices, a music library in seven categories, a mixer
that keeps narration on top, subtitles timed word by word, synthesised effects,
and all of it switchable per video in Remotion Studio without touching the
animation. Two facts shaped every decision more than the feature list did.

The first is that the fourteen published German reels are silent on purpose.
§13–15 record how the owner arrived there, round by round, and his verdicts
stand: no narrator, no music bed. So the engine had to arrive without changing
a frame or a sample of them, and its defaults (voice on, music on) had to apply
only to videos that don't say otherwise.

The second is that this was built where the engine could never be heard. There
is no ElevenLabs key in the container that wrote it, and `api.elevenlabs.io`
(and the docs site) are blocked by its network policy. The owner keeps the key
on his own machine, which is the right place for it. So everything here had to
work, and be checked, with no audio at all, and nothing could be allowed to
fill the gap with something that looked like audio: an estimated timing in a
published video is a subtitle that drifts off the voice, and a placeholder
voice in a published video is the "generic generated voice" the owner already
rejected once (§15).

### The shape of it

```
 narration.de.ts           a line written for the ear:  "Skyr, 200 g: *20 g* Protein."
       │
 speech.ts tokensOf        shown:  Skyr,  200  g:      20  g      Protein.
                           spoken: Skühr, 200  Gramm:  20  Gramm  Protein.   (one token each)
       │
 requestOf → cacheKey      FNV-1a 64 of (spoken text, voice id, model, settings, format)
       │                                 │
 make-voice.mjs ───────────────► public/audio/voice/<key>.mp3            (-16 LUFS, two-pass)
 (ElevenLabs, with timestamps)   public/audio/voice/<key>.alignment.json (as the API returned it)
       │                         src/audio/voice-manifest.json  {key: seconds, words}  (derived)
       ▼
 timeline.ts beatsOf       each beat lasts max(reading time, voice + lead + breath)
       │                   and carries its VoiceLine (file, word times, or "estimated" + a problem)
       ▼
 InfoReelView / Video      cues: voice at beat + 4 frames, effects at the beats that matter
       │
 AudioManager              music × volume × fades × duck(voice spans) · voice at 1 · effects
 Subtitles                 the page of words under way, the spoken word orange
 AudioProblems             Studio: a red list.  Render: throw.
```

Every video carries one `AudioConfig` (`src/audio/config.ts`):

| Field | Default | What it decides |
|---|---|---|
| `language` | `de-DE` | Which script and voice (`en-GB` is the other) |
| `voiceoverEnabled` | `true` | Whether narration plays (and timing follows it) |
| `voiceProfile` | `premium-male` | One of the three voices, below |
| `subtitlesEnabled`, `subtitleMode` | `true`, `word` | Narration as subtitles, word by word or a sentence at a time |
| `musicEnabled`, `musicCategory`, `musicTrack` | `true`, `cinematic`, `auto` | A track by id, or the first cleared track of the category |
| `musicVolume` | `0.35` | The bed's level away from speech |
| `audioDucking` | `true` | Whether the bed dips under the voice |
| `soundEffectsEnabled` | `true` | The synthesised effects |

A video states only where it differs (`audio` on the reel or video), the
defaults fill the rest (`resolveAudio`), and `Root.tsx` hands the result to
Studio as the composition's props with a zod schema, which is what makes
Remotion draw a switch, a dropdown or a slider for each field. Because a voiced
reel is longer than a silent one, the composition's length is computed from its
props (`calculateMetadata`), so flipping the voice on in Studio lengthens the
timeline instead of cutting the narration off.

The fourteen reels say `voiceoverEnabled: false, musicEnabled: false` and keep
their effects. They are proven unchanged rather than assumed: before any code
moved, every composition's duration and beat starts were written down (59 of
them, identical afterwards); `sonntag-checkins` was rendered again and its
decoded audio has the same checksum as the committed, owner-accepted MP4 and
its picture a PSNR of infinity against it; `protein-snacks` hook 2 rendered
byte-identical audio. The English set changed in one place only: its bed now
fades in over a quarter of a second instead of starting at full level, which
the same comparison shows confined to its first 0.3 s.

### The voices and the scripts

| Profile | For | Stability | Similarity | Style | Speed |
|---|---|---|---|---|---|
| `premium-male` | premium and trainer ads: calm, low | 0.60 | 0.80 | 0.15 | 0.95 |
| `energetic-female` | trainee ads, fast feature tours | 0.35 | 0.75 | 0.45 | 1.08 |
| `conversational` | lessons, UGC-style | 0.45 | 0.75 | 0.25 | 1.00 |

The settings are ElevenLabs' `voice_settings`; lower stability gives a wider
emotional range, style exaggerates the speaker, speed is a multiplier around
1.0. The voice ids are empty. ElevenLabs' built-in voices are English speakers
who manage German with an accent, and a native German voice from its library is
the owner's choice by ear, so `make-voice.mjs` refuses to generate for a
profile without an id rather than pick one. A guess here would cost credits and
produce the one thing a listener notices in a second.

The scripts (`src/info/narration.de.ts`) are written to be heard, not
translated from the captions: one thought a sentence, a full stop wherever the
voice should breathe (punctuation is the pause mechanism; nothing else is
needed and nothing else is reliably honoured with alignment), the stressed word
in `*…*`, numbers as digits so the subtitles read "17" while the voice says
"siebzehn", units as the screen writes them. Each reel's script is one line per
beat of the reel (the hook per variant, then the turn, every step, the
question), so the voice lands on the cut it belongs to. QA checks the counts
for every reel, voiced or not, so a flip in Studio never meets a script that
has drifted from its reel. The style is written on each script:

| Style | How it is written |
|---|---|
| `premium-ad` | Short, sure, a little slower; the brand named once, at the end |
| `trainer-ad` | The coach's own week in their words, then the console, then a question |
| `trainee-ad` | Quick, light, second person; one feature a sentence |
| `education` | The number, then where it comes from; units spoken in full |
| `ugc` | As if said to a friend: fragments, "Fehler eins:", a direct question |
| `cinematic` | Few words, long pauses, an image per line (unused so far) |

The narrator still says "du" and never speaks as a coach or a user with
results (§9).

### Pronunciation without losing the subtitles

ElevenLabs says "Skyr" as an English word and reads "RPE" as one syllable, and
"ForgeForm" in a German voice comes out as the German *Forge*. The fix is an
alias map (`ALIASES` in `speech.ts`): "Skyr" is sent as "Skühr", "RPE" as
"Er-Pe-E", "ForgeForm" as "Fordsch-Form", "g" as "Gramm", "kcal" as
"Kilokalorien". It applies to the spoken text only; the subtitles keep the
written word.

The rule that makes that work is that an alias is one token. The line is split
on whitespace into tokens, each token gets its spoken form, and the alignment
the API returns is folded back into words the same way, so the n-th spoken word
is the n-th written word and its timing transfers with no fuzzy matching. An
alias of two words ("Fordsch Form") would shift every word after it by one, and
the subtitles would highlight the wrong word for the rest of the line. The
self-check refuses an alias with whitespace in it.

ElevenLabs' own mechanism, pronunciation dictionaries, was rejected for now: a
dictionary lives on the account (created by an API call, referenced by id and
version, at most three per request), so the cache key would have to include
server-side state the repository doesn't hold, and whether the alignment then
describes the written or the replaced text isn't documented anywhere this could
read. Phoneme rules are limited to some models. The alias map is visible,
versioned with the scripts, and cheap to change: a changed alias is a new
spoken text and therefore a new file.

No alias is proven by this commit. Whether "Fordsch-Form" sounds like the brand
is a question for an ear, on the first generated line.

### The cache key, and why it is not SHA-256

A generated line is paid for, so it must never be requested twice, and it must
never be played under words it wasn't made for. Both follow from the key: a
hash of exactly what decides the audio, in a fixed order (spoken text, voice
id, model id, the five voice settings, the output format). Change any of them
and the line is a new file next to the old one; nothing is overwritten.

The composition has to find the file too, and it runs in a browser while it
renders. SHA-256 there is `crypto.subtle.digest`, which is asynchronous, so
every line would need a `delayRender` before the first frame could be drawn.
FNV-1a over 64 bits is ten synchronous lines (with `BigInt`), the same code in
the script and the composition, and its published test vectors are in the
self-check. Collisions are not a security matter here; at a few hundred lines,
64 bits makes one practically impossible.

`previous_text`/`next_text` would help the voice carry intonation across lines,
and were left out: they change the audio, so they would belong in the key, and
then editing one line would invalidate its neighbours and charge for them again.

### Subtitles from the alignment, never from a guess

`POST /v1/text-to-speech/{voice_id}/with-timestamps` returns the audio as
base64 with an `alignment`: three parallel arrays, one entry per character of
the text sent, with start and end seconds. `wordsFromAlignment` folds runs of
non-whitespace into words (first start, last end), `alignmentProblem` checks
them against the line (same count, same spoken words, in order, inside the
file), and the result goes into the manifest with the file's length. The
response also has a `normalized_alignment`, for the text after ElevenLabs
spelled out numbers; it is stored but not used, because "17" becomes
"siebzehn" there and the tokens no longer line up with what the viewer reads.

The alignment file is kept exactly as returned, and the manifest is derived
from it: `make-voice.mjs` rebuilds any missing manifest entry from the files on
every run, free. So the manifest can be lost or conflicted in a merge without
anything having to be paid for again.

When a line has no file, `voiceLine` still answers, with an estimate (2.6 words
a second at the profile's speed, each word's share by its length) and a
`problem`. That is what lets Studio preview a voiced cut before a single credit
is spent, and the preview says so twice: "Timing geschätzt (keine
Sprachdatei)" under the subtitles, and a red list of what is missing over the
frame. A render never gets that far: `AudioProblems` throws when
`getRemotionEnvironment().isRendering` is true, so `render.mjs` fails with the
list, and `npm run qa` reports the same problems before anyone renders. The
estimate exists only where a person is looking at it.

### The mix

Loudness is set once, offline, on every generated file: ffmpeg's `loudnorm`
in two passes (measure, then one linear gain) to -16 LUFS integrated and -1.5
dBTP. A single pass falls back to dynamic normalisation, which pumps speech.
With every voice line and every track at the same loudness, the composition
needs no metering: the voice plays at 1 and the music at a plain number.
Remotion's `volume` is a linear gain per frame, which is all the composition
should do; trying to measure loudness inside a render would be the wrong tool.

The bed plays at `musicVolume` (0.35, about 9 dB under the voice) with an
8-frame fade-in and a one-second fade-out, and `duckGain` lowers it to 0.3 of
that (another 10.5 dB) wherever a line plays, ramping down over the 6 frames
before a line and back over the 12 after it. Where two lines' ramps overlap the
deeper one wins, so a short gap between lines stays down instead of pumping up
for a few frames. The spans come from the voice cues the view already places,
so a regenerated, longer line moves its dip with it; nobody draws a ducking
curve by hand.

That was checked by ear's substitute: the same voiced reel rendered twice,
ducking on and off, and the difference of the two taken sample by sample.
What is left is exactly the music the ducking removed: about -19.7 dB while
lines play, falling towards silence in the gaps between them. (A first attempt
with `amix` and a weight of -1 added the signals instead of subtracting them;
`amerge` with `pan=c0-c2` is the exact difference.) The voice in that test was
a tone written into the voice folder under the right keys by a scratch script,
then deleted with its manifest entries; nothing generated or faked was
committed.

`npm run qa -- --mix <file>` measures a rendered file: integrated loudness and
true peak (`ebur128`), sample peak (`volumedetect`), and the level of its first
and last 20 ms. It fails on a true peak above -1 dBTP (a platform's re-encode
will clip it) and on a start or end above -45 dBFS (no fade, an audible click).
Loudness itself is reported, not failed: a voiced mix should sit near -16 LUFS,
and a silent reel with only effects measures about -23, which is correct for
what it is.

### Music: a licence or nothing

Every track in `src/audio/music-library.json` records its id, name, category,
length, file, where it came from, its licence (the text, or its name and where
the document is kept), the URL that states it, whether it is cleared for
commercial use, and any credit the licence requires. A track is usable only
when `commercialUse` is true, and the only way that becomes true is a person
reading the licence and setting it: `make-music.mjs add` takes `--commercial`
as a deliberate flag, and QA fails any video whose track is missing, unlicensed,
uncleared, or whose licence asks for a credit its upload text doesn't carry.

Generated music is held to the same rule. ElevenLabs' music terms (the page at
`https://elevenlabs.io/eleven-music-model-specific-terms`, read here only
through search results) grant commercial use per plan, with exceptions (film,
TV, radio, games) and, on some plans, a required credit, and they have changed
more than once in a year. So a generated track goes into the library with that
URL and `commercialUse: false`, and its note says what to check. A script
cannot know which plan the account holds on the day of generation; it can make
sure nobody publishes before somebody has looked.

The library starts with the English set's three synthesised beds, our own
work, marked `autoSelect: false` so that automatic selection never hands the
"generic corporate music slop" of §14 to a new video. That leaves every German
category empty, and a video that turns music on in one fails QA with "no
licensed track in the … category". That is the intended state: an empty
category is a missing purchase, not something for code to paper over with a
fallback.

### Effects

The effects stay synthesised in `make-audio.mjs` (no licence question exists),
and three were added to the four the reels use: `click` (a UI tap), `impact` (a
weight set down) and `notify` (a message arriving; two sine notes, nobody's
ringtone). They are named in one union type, so a typo is a compile error. The
reels' choice of when to play them did not change: a part opening, the turn, a
punchline, a line landing. The new ones are there for a voiced cut that needs
them, not for every animation.

### English

The language switch selects the script and the voice. There is no English
script for any reel, and the engine says so instead of translating: QA prints
"No English voice-over script yet for 14 of 14 reels", and a reel switched to
`en-GB` in Studio shows "no English voice-over script … yet" and refuses to
render. The screens and captions of these reels are German captures and German
lines; an English cut needs English captures as well as a script, which is why
the switch was not stretched to cover them.

### Costs

A request costs its characters. For the multilingual v2 model, search-result
snippets of ElevenLabs' pricing page said $0.10 per 1,000 characters in
November 2026 (one cached copy said $0.08); the page itself could not be read
from here, so the figure is unverified and `make-voice.mjs` says so next to
every estimate. Every script of every reel in one voice is 134 lines and 4,872
characters, about half a dollar at that price, and each further voice profile
costs the same again. A line identical in two places is one request.
Each request appends its date, key, characters, voice, reel and request id to
`marketing/audio-usage.jsonl`, which is committed with the audio.

### What was checked against what

The ElevenLabs documentation pages were blocked. The request and response
shapes were taken from the official JavaScript SDK (`@elevenlabs/elevenlabs-js`
2.80.0, downloaded from npm and read): the endpoint path, the `xi-api-key`
header, the `output_format` query parameter, the body fields (`text`,
`model_id`, `voice_settings` with `stability`, `similarity_boost`, `style`,
`use_speaker_boost`, `speed`), the response (`audio_base64`, `alignment` with
the three character arrays, `normalized_alignment`), and the music body
(`prompt`, `music_length_ms`, `force_instrumental`). The places that rest on
that rather than the docs are marked `// unverified against docs:` in the code:

| Where | What was assumed | Checked on 30 Nov 2026 |
|---|---|---|
| `scripts/make-voice.mjs` (response) | The with-timestamps response shape above | Confirmed by the API's OpenAPI spec |
| `scripts/make-voice.mjs` (price) | $0.10 per 1,000 characters | **Still unverified**: the pricing page is on `elevenlabs.io`, which the network doesn't allow, and the key can't read the subscription |
| `scripts/lib/audio.mjs` | The request id is in `request-id` or `x-request-id` | **Wrong**: it is `x-trace-id`; fixed |
| `scripts/make-music.mjs` (body) | The music request fields above | Confirmed by the spec |
| `scripts/make-music.mjs` (response) | `POST /v1/music` answers with the audio bytes | Confirmed: `audio/*`, plus a `song-id` header |
| `src/audio/config.ts` | `eleven_multilingual_v2` is the model to use for German | It is the endpoint's default `model_id`, and `language_code` doesn't apply to it |

The check, once the key arrived, read `api.elevenlabs.io/openapi.json` (the
spec the API publishes for itself, on the one ElevenLabs host the network
allows) and made free calls. The one wrong guess was the header: the SDK's
error type reads `x-request-id`, but the API never sends one, so every usage
line would have logged a null request id without failing anything. A
request id nobody looked at until a billing question came up is exactly the
kind of value no test notices. The key is restricted: it can read the voice
library and (presumably) speak, but `GET /v1/models` answers 401
`missing_permissions` (`models_read`), so the model list was read from the
spec rather than the account.

The first real request then failed for a reason none of the six covered: the
account is on the free plan, and **a free account cannot use library voices
through the API** (402 `paid_plan_required`), whatever the library says. Every
voice the owner chose shows `free_users_allowed: true` in
`GET /v1/shared-voices`, which describes the website, not the API. The script
had also sent all twelve lines into the same refusal one after another, so it
now stops at the first 401, 402, 403 or 429: a refusal of the account is a
verdict on every line, not a fault in one (the same shape as the app's dead
session in `docs/auth-session-expiry.md`).

**The first listen (1 Dec 2026).** With a paid plan, `konsole-funktionen` was
voiced in David on `eleven_multilingual_v2` with the premium-male settings
above, and the owner heard it as "too robotic and monotone". The settings were
the likelier cause than the voice: stability 0.60, style 0.15 and speed 0.95
is the recipe for a flat read. An A/B of the same three lines (David and Felix,
each with livelier v2 settings and on `eleven_v3` with stability 0.5 alone) was
cheaper than another round of guessing, and he picked Felix on v3 as "the
closest". So the model is now `eleven_v3`, which gets `stability` alone
(`settingsOf` in `speech.ts`; what isn't sent isn't in the cache key, so an
unused setting can't make a new file), and the coach reels use Felix. v3
returns a character alignment for German like v2 does, so word subtitles work
unchanged. David's twelve lines were deleted; the usage log keeps their record.
The profile table above still describes the v2 settings; for v3 only the
stability column is sent.

**Scripts, RPE and music (1 Dec 2026).** On Felix the owner then heard the
feature tour's script as "AI-like and not really coherent": a list of
fragments ("Alles in einer Konsole.") gives a voice nothing to connect, so it
reads every line as a fresh announcement. All fourteen scripts were rewritten
as spoken sentences that follow on from each other, keeping every beat, fact
and number. "Er-Pe-E" said the E twice; of `R.P.E.`, `RPE` and `R-P-E` he
picked the first by ear (the speech-to-text check transcribed all of them as
"RPE" and couldn't tell them apart, so only an ear could). He then asked for
music that fits, which reverses §14 for the voiced cuts. Three Eleven Music
tracks were generated, one per kind of reel (`coach-focus` for coaches,
`gym-drive` for training, `kitchen-lofi` for nutrition), written in the prompt
to leave room for a voice and to avoid the "corporate" sound of §14. They
entered the library uncleared, as the engine requires; the owner confirmed
his Starter plan lists a commercial licence for speech and music, and that
confirmation, not this code, is what flipped `commercialUse`. Each reel names
its track (`musicTrack`) in its data; the published silent reels still have
music off.

One assumption isn't in the SDK at all and is checked at runtime instead: that
`alignment.characters` spells out the text that was sent, spaces included. If
it doesn't, the word count won't match and QA says which line.

### What no compiler or test here can tell you

- **Whether a licence is true.** QA checks that a licence is written down and
  that someone cleared it. It cannot check that the text is the track's, or
  that the plan held at generation allowed the use.
- **Whether a word is said right.** The aliases are guesses until heard;
  "Fordsch-Form" especially. Listen to the first generated line of every alias.
- **Whether the voice is good.** The voice ids and the settings per profile are
  starting points. The owner's ear decided every round of this engine so far.
- **Sync drift below a frame.** Re-encoding a normalised MP3 can shift its start
  by the encoder's priming (a few tens of milliseconds); the alignment is the
  API's, measured on the file before normalisation. That is under a frame at
  30 fps, so subtitles stay on the word, but a test that compares the two
  exactly would fail for a reason nobody can hear.
- **Whether music suits the cut.** Automatic selection picks the first cleared
  track of a category, which is a default, not a choice.

### The lesson

The rule this engine is built around is that **a value that stands in for a
measurement must never be able to leave the room it was made in**. An estimated
timing is useful in Studio and harmful in a file; a track whose licence is
"probably fine" is useful in a draft and a liability in a post; a placeholder
voice was useful in §9 and the reason for §15. Each of them looks exactly like
the real thing to every type and every test, so the engine marks them where
they are made (`estimated`, `commercialUse: false`, an empty voice id) and
refuses them at the only two doors out, the render and QA. The same shape
recurs in the app's own history (a plausible default weight read as a real
one showed a new user 21.6 kg lost, `docs/weight-goal-defaults.md`): a stand-in is safe only while
something downstream can tell it apart from the real value.
