# ForgeForm short-form video engine

Vertical marketing videos (TikTok, Reels, Shorts) built from **real captures of
the app**, German first. Strategy and rules live in `docs/marketing/`; this
folder is the machinery.

| Path | What it is |
|---|---|
| `src/videos.de.ts` | **The primary set**: 18 German videos as data (hooks, scenes, captions, upload description) |
| `src/videos.ts` | The English set (17), and the combined list the compositions are made from |
| `src/regions.ts` | Named regions of the screenshots that cameras and crops focus on |
| `src/theme.ts` | App design tokens, safe zones, tempos, the native text colours |
| `src/components/` | `ScreenRecording` (+ `Backdrop`), `NativeText`, `Captions` (+ `Label`), `AnimatedCounter`, `AudioManager` |
| `src/scenes/SceneView.tsx` | One renderer per scene type, including `VideoHook` |
| `src/Video.tsx`, `src/Root.tsx` | One composition renders any config; one composition per video, language and hook variant |
| `public/marketing/screenshots/<de\|en>/` | The captures (see `INVENTORY.md` there) |
| `capture/` | `seed-trainer.mjs` (trainer + six clients on a local API), `capture.mjs` (Playwright), `reset-local.sh` |
| `scripts/` | `render.mjs`, `qa.mjs` (retention rules), `make-audio.mjs` (our own music and SFX) |
| `analytics/` | `performance.csv` (fill in), `swipe-file.csv` (research log), `analyze.mjs` |
| `videos/de/` | The rendered German MP4s, each with its upload description (`<id>.txt`), committed so they survive this container |

## Commands

```bash
cd marketing
npm install

npm run studio                  # Remotion Studio: preview and scrub every composition
npm run qa                      # check every config against docs/marketing/retention-framework.md
npm run render -- --lang de     # German MP4s → out/videos/de/  (no flag: both languages)
npm run render -- de-protein-math        # one video
npm run render -- --lang de --variants   # also hook variants 2 and 3 (de-<id>--h2, --h3)
npm run stills -- --lang de     # QA frames every 1.5 s → out/qa/<id>/
npm run analyze                 # read analytics/performance.csv
```

`REMOTION_BROWSER=/path/to/chrome-headless-shell` uses an installed headless
Chrome; without it Remotion downloads its own. Rendering takes about 25 s per
video on four cores.

## Making a new video

1. Pick a concept from `docs/marketing/video-concepts.md` (or add one there:
   every video is written up before it's edited).
2. Add a config to `src/videos.de.ts` with three hooks, scenes and captions in
   German. Reuse a region from `src/regions.ts` or measure a new one on a 10%
   grid of the capture.
3. `npm run qa`, then `npm run stills -- de-<id>` and look at the contact sheet.
4. `npm run render -- de-<id>` and watch it at phone size, muted and unmuted,
   against the checklist in `docs/marketing/creative-playbook.md` §6.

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

- It looks like a post, not an ad: full-screen captures, platform-style text
  boxes, hard cuts, no logo card or store chip. The link goes in the upload
  description (`docs/marketing/video-engine.md` §8).

- No screen is drawn or edited. A video that needs a screen the app doesn't
  have waits for the app.
- A number on screen is the app's (demo data, labelled) or a cited study's.
- No testimonials, user counts or results we don't have (`founder/facts.md`).
- The music and sound effects are synthesised by `make-audio.mjs`; no
  third-party track is used, so nothing needs a licence (GEMA included).
