# Handover: the marketing shorts (state of 30 Nov 2026)

For the next session picking up the short-form video work. Read this first,
then `docs/marketing/video-engine.md` §13–16 (the current format) and
`marketing/README.md` (commands). Branch: `claude/sharp-noether-e30cj9` (the earlier work came from `ccr-9c292c39-mn64tf`). Everything
below is committed and pushed there; no PR exists (none was asked for).

## What exists now

**30 German shorts**, rendered and committed in `marketing/videos/de/`, each
with its upload text (`<id>.txt`: caption, link line, hashtags):

| For | Reels |
|---|---|
| Coaches (15) | `sonntag-checkins`, `chats-tabellen`, `stille-kuendigung`, `onboarding-schnell`, `ruhetag-ziele`, `programm-bibliothek`, `trainingsrueckblick`, `konsole-funktionen` (feature tour), `montag-routine`, `trainingstreue-ampel`, `ernaehrung-einblick`, `rpe-lesen`, `kundenakte`, `kunden-limit`, `pro-fuer-kunden` |
| Users (14) | `app-funktionen` (feature tour), `ober-unter-plan`, `protein-snacks`, `protein-rechnung`, `kalorien-fehler`, `progression`, `waage-panik`, `abnehmen-tempo`, `makros-kcal`, `naehrwerte-quelle`, `barcode-scan`, `uebungsbibliothek`, `training-loggen`, `ein-tag` |
| Both (1) | `coach-oder-solo` |

All are the same format (`silent: true` in `src/info/reels.de.ts`), 18–25 s,
made for TikTok first:

1. **Problem** (~3 s): the hook as the viewer's own situation, over a growing,
   shaking pile of plain notification cards (`Pain` in `InfoReelView.tsx`).
2. **Turn** (~1.5 s): the pile falls away, a line on an orange slab, a clank.
3. **Proof**: the real app screen fills the frame, dimmed; the row the line is
   about lights up; its number lifts out on a white, orange-ringed card with a
   dashed line back to it. Caption on a dark backing.
4. **Payoff**: the punchline on an orange slab, a ding.
5. **Close**: a question in the viewer's words (comment keyword where there is one).

No narrator, **no music** (the sound is picked at upload from TikTok's /
Instagram's library), only own effects (`pop`, `clank`, `ding`, `whoosh` from
`scripts/make-audio.mjs`). There are no voice files any more.

The **English set** (`src/videos.ts`, rendered by `src/Video.tsx`, 17 videos,
not committed as MP4s) is the old screen-recording format and was not touched
in the later rounds. It still uses the synthesised music beds.

## The owner's verdicts, in order (don't repeat these mistakes)

The look went through many rounds. Each verdict is a rule now:

| Round | Verdict | Rule it left |
|---|---|---|
| Ad look (logo card, store chip, kinetic titles) | "reads like software ads" | Looks like a post: no logo, no store chip; link goes in the upload text |
| Native post look | "promo for a corporate" | Teach or show a problem, not the product |
| Card-game info reel | "too close to the reference" (a One Piece TCG combo reel) | Take the reference's *effects*, never its *shapes* |
| Training-log / phone frame | "screens don't show it's an app, not consistent" | The app must be obvious and consistent |
| Notes-app look | "too much notes, nothing of the app" | The app is on screen in every chapter |
| Reference mechanics again | "too much of a copy" | No yellow pill header, fanned cards, connector lines, badge, dashes |
| **"In the app" + barbell** (owner picked from 2 mockups) | accepted look | Current proof style (§12) |
| Narrated lessons | "not engaging enough, especially PTs" | Problem first, no narrator, short (§13) |
| Synth music bed | "generic corporate music slop" | No music in the file (§14) |
| Leftover synthetic voice | "still have the generated voice" | Silent reels never play voice (§15) |

What worked: **showing two still mockups and asking** before building. Six
rounds of guessing the look cost far more than two questions did.

Owner preferences: German first; short and problem-led; the app visible; no
demo-data labels (he didn't want them, but a demo figure is never presented
as a real client's result); terse feedback, so ask with images when unsure.

## Rules that are not optional

- Every app screen is a **real capture** over the seeded demo data. Never
  draw or edit an app screen. The pain-pile cards imitate no product (no
  messenger green, no spreadsheet grid).
- No fabricated testimonials, user counts or results. Numbers are the app's
  or a cited study's (protein: Morton et al. 2018, named in the reel/post).
- Food values: `qa.mjs` recomputes kcal/protein from the app's BLS file by
  `bls` code; `says` is the protein exactly as the app's screen shows it
  (the app rounds its own way: 23.3 g shows as 24 g; possibly an app defect).
- Exercise names as the app's library names them.
- Run `npm run qa` before rendering; look at stills before a full render.

## How to work

```bash
cd marketing
npm run qa                                         # rules, lengths, food values
REMOTION_BROWSER=$(ls -d /opt/pw-browsers/chromium_headless_shell-1243/*/)chrome-headless-shell \
  node scripts/render.mjs de-sonntag-checkins       # one; --lang de for all
cp out/videos/de/<id>.mp4 out/videos/de/<id>.txt videos/de/   # then commit
```

A reel is data in `src/info/reels.de.ts` (`InfoReel` in `src/info/types.ts`):
`hooks` (3 variants, ≤ 9 words; `hooks[0]` opens the reel), `pain` (the card
pile), `intro.vo` (the turn line), `chapters[].steps[]` (each step: `vo` is the
caption, `item` a pop-out number or a screen, `screen` the capture behind it,
`line`/`callout` for text and punchline), `outro`, `post`. Screen regions are
in `src/regions.ts` (`M` for the console's phone captures, `R` for the rest;
per-food protein rows `protein1–3`, `exKniebeuge`/`exWaden` for library rows
that aren't first).

Quick stills: the scratchpad helper rendered chosen frames with
`@remotion/renderer`'s `renderStill` (bundle `src/index.ts`, `outputLocation`
for media, `output` for stills); `npm run stills` also exists.

## Capturing new app screens

Needs the local stack (Postgres 16, the API on :5080, the web bundle on :4173;
commands in `marketing/README.md` and `capture/reset-local.sh`). The seeded
German data (trainer `nina.coach`, six clients) is in the local DB; **don't
reset** unless you reseed (`node capture/seed-trainer.mjs`).

- `LANG=de node capture/capture.mjs <group> [shot,shot]`. Groups:
  `console-desktop`, `console-mobile`, `trainee` (food details and library
  shots), `client`.
- The browser client **doesn't sync** after sign-in (app defect, documented
  in `public/marketing/screenshots/INVENTORY.md`), so trainee captures only
  work for data the app holds itself (BLS foods, built-in exercises). The
  workout/plan/diary/weight/progress/scanner shots are older dark-theme store
  captures; new ones are light.
- Too many sign-ins trip the auth rate limit (429): restart the API to clear it.
- The Food tab's add buttons sit below the fold and a wheel doesn't scroll a
  touch page: the capture opens them on a tall viewport, then shrinks it.

## Open items

- **Voice**: none. If the owner (or a PT) records lines, set `silent` off on a
  reel and see `scripts/make-voice.mjs`: a recording saved under a line's file
  name replaces the placeholder. The single biggest lift for coach reach would
  be a real person saying one line on camera at the start.
- **Hook tests**: each reel has 3 hooks (`de-<id>--h2`, `--h3` compositions);
  post variants and log results in `analytics/performance.csv`
  (`npm run analyze`).
- **Light vs dark screens** mix within user reels until the browser sync is
  fixed and the dark trainee screens can be recaptured.
- **App defects seen on the way** (not fixed, not marketing's to fix): browser
  sync, English exercise names in the German Session Review, "Klienten" vs
  "Kunden", food-details protein rounding, a few "Sie" strings.
- The handle `@forgeform` in older docs is a placeholder.

## Where the reasoning lives

`docs/marketing/video-engine.md` §8–15 tells the whole story, round by round,
with what each verdict taught. `docs/marketing/research.md` holds the research
(F13 POV, F15 chaos vs one screen, §6 coach pains) the current format is built on.
