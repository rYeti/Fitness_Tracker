# ForgeForm short-form video engine

Vertical marketing videos (TikTok, Reels, Shorts) built from **real captures of
the app**, German first. Strategy and rules live in `docs/marketing/`; this
folder is the machinery. **Picking this up? Start with `HANDOVER.md`.**

| Path | What it is |
|---|---|
| `src/info/reels.de.ts` | **The primary set**: German info reels as data (intro, hooks, chapters of narrated steps, outro, upload description); six for coaches, five for solo users |
| `src/info/` | `InfoReelView.tsx` (the dimmed app stage, the lit row and its number, the chip, the barbell), `timeline.ts` (beats from reading time or the voice), `narration.de.ts` (the German voice-over scripts, edit by hand) |
| `src/audio/` | The audio engine (§16): `config.ts` (the one audio config, its defaults, the Studio schema, the voice profiles), `speech.ts` (pronunciation, cache key, alignment), `mix.ts` (fades, ducking), `music-library.json` (every track with its licence), `voice-manifest.json` (generated) |
| `public/audio/voice/`, `public/audio/music/` | Generated voice (`<key>.mp3` + `<key>.alignment.json`) and licensed music: committed, never regenerated for nothing |
| `src/videos.ts` | The English set (17) in the older screen-recording format |
| `src/regions.ts` | Named regions of the screenshots that cameras and crops focus on |
| `src/theme.ts` | App design tokens, safe zones, tempos, the native text colours |
| `src/components/` | `ScreenRecording` (+ `Backdrop`), `NativeText`, `Captions` (+ `Label`, `Subtitles`, `AudioProblems`), `AnimatedCounter`, `AudioManager` (voice, music, effects, ducking) |
| `src/scenes/SceneView.tsx` | One renderer per scene type, including `VideoHook` |
| `src/Video.tsx`, `src/Root.tsx` | One composition renders any config; one composition per video, language and hook variant |
| `public/marketing/screenshots/<de\|en>/` | The captures (see `INVENTORY.md` there) |
| `capture/` | `seed-trainer.mjs` (trainer + six clients on a local API), `capture.mjs` (Playwright), `reset-local.sh` |
| `scripts/` | `render.mjs`, `qa.mjs` (retention rules, licences, voice and alignment; `--mix` for a rendered file), `make-voice.mjs` (ElevenLabs voice-over), `make-music.mjs` (the music library), `make-audio.mjs` (our own sound effects; the beds only for the English set), `selfcheck.mjs` |
| `analytics/` | `performance.csv` (fill in), `swipe-file.csv` (research log), `analyze.mjs` |
| `videos/de/` | The rendered German MP4s, each with its upload description (`<id>.txt`), committed so they survive this container |

## Commands

```bash
cd marketing
npm install

npm run studio                  # Remotion Studio: preview and scrub every composition
npm run qa                      # audio self-check, then every config against the retention rules and the audio rules
npm run qa -- --mix out/videos/de/<id>.mp4   # a rendered file: integrated loudness, true peak, fades
npm run render -- --lang de     # German MP4s → out/videos/de/  (no flag: both languages)
npm run render -- de-warnsignale         # one video
npm run render -- --lang de --variants   # also hook variants 2 and 3 (de-<id>--h2, --h3)
npm run stills -- --lang de     # QA frames every 1.5 s → out/qa/<id>/
npm run analyze                 # read analytics/performance.csv
```

### Sound (docs/marketing/video-engine.md §16)

```bash
export ELEVENLABS_API_KEY=…      # only on a machine that should spend credits; never written to a file
npm run voice                    # voice-over for every reel whose config has it on (none today)
npm run voice -- sonntag-checkins          # one reel, even if its voice is off (to switch it on in Studio)
npm run voice -- --all --profile energetic-female   # price or generate every script in another voice
npm run voice -- --preview sonntag-checkins --hook 2   # the narration alone, on the reel's timeline → out/preview/
npm run music -- list            # the library: licence and clearance of every track
npm run music -- add ~/Downloads/track.mp3 --id cine-01 --name "…" --category cinematic \
  --source "<shop or URL>" --licence "<licence text, or its name and where the PDF is kept>" --commercial
npm run music -- generate --id cine-02 --category cinematic --prompt "slow cinematic strings, no vocals" --seconds 30
npm run music -- preview cine-01 # the track alone with the composition's fades and volume → out/preview/
```

Without a key, `npm run voice` lists each line with its cache key, its characters
and the cost estimate, and generates nothing. A line already generated is never
requested again; a changed line, voice or setting is a new file. Every request
is logged in `audio-usage.jsonl`. Before the first generation, choose a German
voice per profile in the ElevenLabs voice library and put its id in `VOICES`
(`src/audio/config.ts`): an empty id is refused rather than guessed.

To switch a reel to voiced: generate its lines, open it in Studio, turn on
`voiceoverEnabled` (and pick music, subtitles, volume) in the props panel, look
and listen, then copy the setting into the reel's `audio` in `reels.de.ts` and
render. A voiced reel without its audio shows red in Studio ("Timing geschätzt")
and refuses to render; `npm run qa` names what is missing.

`REMOTION_BROWSER=/path/to/chrome-headless-shell` uses an installed headless
Chrome; without it Remotion downloads its own. Rendering takes about 25 s per
video on four cores.

## Making a new video

1. Write the reel in `src/info/reels.de.ts`: what the viewer learns comes first,
   the app is one step in it, shown as a `screen` item with a region from
   `src/regions.ts` (`M` for the console's phone layout).
2. Write its voice-over in `src/info/narration.de.ts` (one line per beat; QA
   says when the count is off), set its `audio` overrides, run
   `npm run voice -- <id>` if it is voiced, then `npm run qa`.
3. `npm run stills -- de-<id>` and look at the frames next to the other reels:
   consistency is judged across reels, not per frame.
4. `npm run render -- de-<id>` and watch it at phone size, with sound.

A regenerated voice needs no change to the reel: the timing and the subtitles
follow the new file's alignment.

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
- The sound effects are synthesised by `make-audio.mjs`, so they need no
  licence (GEMA included). The published German reels carry no music; the
  sound comes from the platform's library at upload. A video that does carry
  music takes it only from `src/audio/music-library.json`, where a track is
  usable once its licence is recorded and cleared for commercial use (§16).
