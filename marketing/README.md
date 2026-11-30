# ForgeForm short-form video engine

Vertical marketing videos (TikTok, Reels, Shorts) built from **real captures of
the app**, German first. Strategy and rules live in `docs/marketing/`; this
folder is the machinery. **Picking this up? Start with `HANDOVER.md`.**

| Path | What it is |
|---|---|
| `src/info/reels.de.ts` | **The primary set**: German info reels as data (intro, hooks, chapters of narrated steps, outro, upload description); six for coaches, five for solo users |
| `src/info/` | `InfoReelView.tsx` (the dimmed app stage, the lit row and its number, the chip, the barbell), `timeline.ts` (beats from the voice lengths), `voice-manifest.json` (generated) |
| `public/voice/`, `voice/SCRIPT.de.md` | One MP3 per spoken line (placeholder voice until someone records the script) and the script that names each file |
| `src/videos.ts` | The English set (17) in the older screen-recording format |
| `src/regions.ts` | Named regions of the screenshots that cameras and crops focus on |
| `src/theme.ts` | App design tokens, safe zones, tempos, the native text colours |
| `src/components/` | `ScreenRecording` (+ `Backdrop`), `NativeText`, `Captions` (+ `Label`), `AnimatedCounter`, `AudioManager` |
| `src/scenes/SceneView.tsx` | One renderer per scene type, including `VideoHook` |
| `src/Video.tsx`, `src/Root.tsx` | One composition renders any config; one composition per video, language and hook variant |
| `public/marketing/screenshots/<de\|en>/` | The captures (see `INVENTORY.md` there) |
| `capture/` | `seed-trainer.mjs` (trainer + six clients on a local API), `capture.mjs` (Playwright), `reset-local.sh` |
| `scripts/` | `render.mjs`, `qa.mjs` (retention rules), `make-voice.mjs` (narration), `make-audio.mjs` (our own sound effects; the beds only for the English set) |
| `analytics/` | `performance.csv` (fill in), `swipe-file.csv` (research log), `analyze.mjs` |
| `videos/de/` | The rendered German MP4s, each with its upload description (`<id>.txt`), committed so they survive this container |

## Commands

```bash
cd marketing
npm install

npm run studio                  # Remotion Studio: preview and scrub every composition
node scripts/make-voice.mjs     # narration for new or changed lines (Piper), then the manifest
npm run qa                      # check every config against docs/marketing/retention-framework.md
npm run render -- --lang de     # German MP4s → out/videos/de/  (no flag: both languages)
npm run render -- de-warnsignale         # one video
npm run render -- --lang de --variants   # also hook variants 2 and 3 (de-<id>--h2, --h3)
npm run stills -- --lang de     # QA frames every 1.5 s → out/qa/<id>/
npm run analyze                 # read analytics/performance.csv
```

`REMOTION_BROWSER=/path/to/chrome-headless-shell` uses an installed headless
Chrome; without it Remotion downloads its own. Rendering takes about 25 s per
video on four cores.

## Making a new video

1. Write the reel in `src/info/reels.de.ts`: what the viewer learns comes first,
   the app is one step in it, shown as a `screen` item with a region from
   `src/regions.ts` (`M` for the console's phone layout).
2. `node scripts/make-voice.mjs` (needs `pip install piper-tts` and
   `PIPER_MODEL` pointing at `de-thorsten-low.onnx`; existing files are kept,
   so a recorded line is never overwritten), then `npm run qa`.
3. `npm run stills -- de-<id>` and look at the frames next to the other reels:
   consistency is judged across reels, not per frame.
4. `npm run render -- de-<id>` and watch it at phone size, with sound.

To replace the placeholder voice, record the lines in `voice/SCRIPT.de.md`,
save each as the MP3 named there, run `make-voice.mjs` and render again: the
timing follows the recording.

## Recapturing the app

Everything on screen is the app; only the camera and the crop are ours. To
recapture (after a UI change, or to get a screen a queued concept needs):

```bash
# Postgres 16, .NET 10 and Flutter on PATH; see store/screenshots/README.md for the stack
cd fittnes_tracker && flutter build web --release --no-web-resources-cdn --dart-define=FORGE_API_URL=http://127.0.0.1:5080/
E2E_API_ORIGIN=http://127.0.0.1:5080 node ../e2e/tools/serve-web.mjs --port 4173 &   # the CSP must allow the local API
cd ../marketing/capture
./reset-local.sh                 # fresh database + API on :5080 (the seed is not idempotent)
node seed-trainer.mjs            # German data; --lang en for English names
LANG=de node capture.mjs         # → public/marketing/screenshots/de/
```

For English captures, reset, `node seed-trainer.mjs --lang en`, then
`LANG=en node capture.mjs`. The trainee screens (`trainee/`) are the store
listing's captures (`store/screenshots/out/<lang>/`), copied in.

**Known limit:** the browser client currently never sends a sync request after
sign-in (it waits 30 s for the sync lease and gives up), so a coached client's
own phone screens come up empty in a browser. That's why `client/` holds only
the profile screen and the trainee screens come from the 9 November store
capture. Recorded in `docs/marketing/video-engine.md` §6.

## Rules that aren't optional

- Coach reels open on the coach's own problem, with no narrator (`silent: true`; §13).
- No music in the file: pick the sound at upload, from TikTok's or Instagram's own library (§14).
- It teaches first and the app is the picture: the real screen fills the
  frame, dimmed; the row that matters lights up and its number lifts out;
  a barbell gets a plate for every part. The reference reel's pace, none of
  its shapes; no device mockup, logo or store chip; the link goes in the
  upload description (`docs/marketing/video-engine.md` §8–12).
- The narrator says "du" and never speaks as a coach or a user with results.

- No screen is drawn or edited. A video that needs a screen the app doesn't
  have waits for the app.
- A number on screen is the app's (seeded demo data, never presented as a
  real client's result) or a cited study's.
- No testimonials, user counts or results we don't have (`founder/facts.md`).
- The sound effects are synthesised by `make-audio.mjs` and no track is baked
  in, so the files need no licence (GEMA included); the music comes from the
  platform's library at upload, under the platform's licence.
