#!/usr/bin/env node
/**
 * Checks every video config against the mechanical rules of
 * docs/marketing/retention-framework.md before anything is rendered. The
 * judgement rules (is the hook specific, is the payoff delivered) are the human
 * checklist in creative-playbook.md §6; this catches what a script can.
 *
 * The TypeScript config is compiled with the esbuild Remotion already installs,
 * so the check reads exactly what the compositions render.
 *
 * The audio is checked here too (video-engine.md §16): every video's music is in the library,
 * licensed for commercial use and on disk; a voiced video has its script, its audio and an
 * alignment that covers every word; every script fits its reel's beats.
 *
 * Usage: npm run qa                                   (runs the audio self-check first)
 *        npm run qa -- --mix out/videos/de/<id>.mp4   loudness, peaks and fades of a rendered file
 */
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { loadSrc, loudness, rmsAt, root, seconds as durationOf } from './lib/audio.mjs';

// ── a rendered file's mix: what the ear would catch, measured ──
const mixAt = process.argv.indexOf('--mix');
if (mixAt >= 0) {
  const file = process.argv[mixAt + 1];
  if (!file || !existsSync(file)) { console.error('--mix <rendered .mp4 or .wav>'); process.exit(1); }
  const l = loudness(file), length = durationOf(file);
  const head = rmsAt(file, 0, 0.02), tail = rmsAt(file, length - 0.02, 0.02);
  const fails = [];
  if (l.truePeak > -1) fails.push(`true peak ${l.truePeak} dBTP is above -1 dBTP: it clips once the platform re-encodes it`);
  if (head > -45) fails.push(`the first 20 ms are at ${head} dBFS: it starts without a fade`);
  if (tail > -45) fails.push(`the last 20 ms are at ${tail} dBFS: it is cut off, not faded`);
  console.log(`${file}\n  integrated ${l.lufs} LUFS · true peak ${l.truePeak} dBTP · sample peak ${l.maxVolume} dB · first 20 ms ${head} dBFS · last 20 ms ${tail} dBFS`);
  if (!(l.lufs >= -18 && l.lufs <= -12)) console.log('  note: a mix with a voice should sit near -16 LUFS (the platforms normalise to about -14); one with only effects is quieter, which is fine');
  for (const f of fails) console.log(`  ✗ ${f}`);
  process.exit(fails.length ? 1 : 0);
}

if (!existsSync(resolve(root, 'public/audio/notify.wav'))) execFileSync('node', [resolve(root, 'scripts/make-audio.mjs')], { stdio: 'ignore' });
const { VIDEOS, timeline, sceneSeconds, REELS_DE, beatsOf, stripMarks, SCRIPTS, resolveAudio, pickTrack, trackProblem, MUSIC_LIBRARY, MUSIC_CATEGORIES } = await loadSrc(`
  export { VIDEOS } from './videos'; export { timeline, sceneSeconds } from './timing'; export { REELS_DE } from './info/reels.de';
  export { beatsOf, stripMarks, SCRIPTS } from './info/timeline';
  export { resolveAudio, pickTrack, trackProblem, MUSIC_LIBRARY, MUSIC_CATEGORIES } from './audio/config';`);

/** What stops a video's audio from going out as configured. `voice` is what the view itself reports. */
function audioProblems(audio, post, voice) {
  const problems = [...new Set(voice)];
  const tp = trackProblem(audio);
  if (tp) problems.push(`music: ${tp}`);
  const track = audio.musicEnabled ? pickTrack(audio) : undefined;
  if (track && !existsSync(resolve(root, 'public', track.file))) problems.push(`music: ${track.file} is missing`);
  if (track?.attribution && !(post ?? '').includes(track.attribution)) problems.push(`music: its licence needs the credit "${track.attribution}" in the upload text`);
  return problems;
}
const FPS = 30;
const PRODUCT = new Set(['product', 'promo']);
const words = (s = '') => s.split(/\s+/).filter(Boolean).length;
const textOf = (s) => [s.text, s.sub, s.caption, ...(s.lines ?? []), ...(s.items ?? [])].filter(Boolean).join(' ');

let failures = 0;
const counts = {};
for (const v of VIDEOS) {
  counts[v.lang] ??= {};
  const problems = [];
  const { starts, total } = timeline(v);
  const seconds = total / FPS;
  counts[v.lang][v.category] = (counts[v.lang][v.category] ?? 0) + 1;

  // O1: frame 0 is the hook
  if (v.scenes[0].type !== 'hook') problems.push('O1 first scene is not a hook');
  // O2: every hook variant readable in ~1.5 s
  for (const [i, h] of v.hooks.entries()) if (words(h) > 9) problems.push(`O2 hook ${i + 1} has ${words(h)} words (max 9): "${h}"`);
  if (v.hooks.length < 3) problems.push('Each video carries three hook variants for testing');
  // O4: real app on screen by 3 s in product and promo videos
  const appTypes = new Set(['phone', 'desktop', 'zoom', 'split', 'montage', 'compare']);
  const firstApp = v.scenes.findIndex((s) => appTypes.has(s.type) || (s.type === 'hook' && s.shot));
  if (PRODUCT.has(v.category) && (firstApp < 0 || (v.scenes[firstApp].type !== 'hook' && starts[firstApp] > 3.2 * FPS)))
    problems.push('O4 product video shows no app screen within 3 s');
  // B3: caption pace and on-screen word count
  v.scenes.forEach((s, i) => {
    const secs = sceneSeconds(s, v);
    if (s.caption && words(s.caption) > 12) problems.push(`B3 scene ${i + 1} caption has ${words(s.caption)} words (max 12)`);
    if (s.type !== 'list' && s.type !== 'chaos' && words(textOf(s)) / secs > 4.5) problems.push(`B3 scene ${i + 1} asks for ${(words(textOf(s)) / secs).toFixed(1)} words/s`);
    if (secs > 4.6 && !['counter', 'list', 'chaos', 'compare', 'macros', 'montage'].includes(s.type)) problems.push(`B1 scene ${i + 1} holds ${secs.toFixed(1)} s`);
    for (const shot of [s.shot, s.left?.shot, s.right?.shot, ...(s.shots ?? []).map((m) => m.shot)].filter(Boolean))
      if (!existsSync(resolve(root, 'public/marketing/screenshots', v.lang, shot))) problems.push(`B4 scene ${i + 1} uses a missing capture: ${v.lang}/${shot}`);
  });
  // P2/P3: CTA last and short
  const last = v.scenes.at(-1);
  if (last.type !== 'cta') problems.push('P3 the video does not end on its CTA');
  else if (sceneSeconds(last, v) > 3.5) problems.push('P2 CTA longer than 3.5 s');
  // Length: 15–35 s by default
  if (seconds < 15 || seconds > 35) problems.push(`length ${seconds.toFixed(1)} s is outside 15–35 s`);

  // Native, not an ad (video-engine.md §8): the CTA is a line in the account's voice, and the
  // link, store and hashtags go in the upload description, which German videos must carry.
  if (v.lang === 'de' && !v.post) problems.push('the German video has no upload description (post)');
  if (/google play|play store|jetzt (laden|herunterladen)|download now/i.test(last.line ?? '')) problems.push('the closing line reads like an ad; put the store in the post');
  const audio = resolveAudio(v.audio);
  problems.push(...audioProblems(audio, v.post, audio.voiceoverEnabled ? ['voice-over is on, but the screen-recording set has no scripts'] : []));
  console.log(`${problems.length ? '✗' : '✓'} ${v.lang} ${v.id.padEnd(26)} ${seconds.toFixed(1).padStart(5)} s  ${v.category.padEnd(9)} ${v.tempo}`);
  for (const p of problems) console.log(`    ${p}`);
  failures += problems.length;
}

// ── Info reels (src/info/): the German set ──
// The food cards' numbers are the app's BLS data, recomputed here from the same file.
const bls = new Map(JSON.parse(readFileSync(resolve(root, '../fittnes_tracker/assets/data/verified_foods_de.json'), 'utf8')).foods.map((f) => [f.sourceCode, f]));
const noEnglish = [];
for (const r of REELS_DE) {
  const problems = [];
  counts[r.lang] ??= {};
  counts[r.lang][r.category] = (counts[r.lang][r.category] ?? 0) + 1;
  const seconds = beatsOf(r).total / FPS;
  if (r.hooks.length < 3) problems.push('three hook variants for testing');
  for (const [i, h] of r.hooks.entries()) if (words(stripMarks(h)) > 9) problems.push(`O2 hook ${i + 1} has ${words(stripMarks(h))} words (max 9)`);
  if (seconds < 15 || seconds > 60) problems.push(`length ${seconds.toFixed(1)} s is outside 15–60 s`);
  if (!r.post) problems.push('no upload description (post)');
  if (/google play|play store|jetzt (laden|herunterladen)/i.test(r.outro.ask + r.outro.sub)) problems.push('P3 the ending reads like an ad; put the store in the post');
  // the voice-over: every script fits its reel (on or off, so a flip in Studio never meets a broken one);
  // a voiced reel has, for every hook variant, each line's audio and an alignment covering its words
  const beats = beatsOf(r).beats.length;
  for (const [lang, scripts] of Object.entries(SCRIPTS)) {
    const s = scripts[r.id];
    if (!s) { if (lang === 'en') noEnglish.push(r.id); else problems.push(`no German voice-over script (src/info/narration.de.ts)`); continue; }
    if (s.hooks.length !== r.hooks.length) problems.push(`${lang} script has ${s.hooks.length} spoken hooks, the reel ${r.hooks.length}`);
    if (s.lines.length !== beats - 1) problems.push(`${lang} script has ${s.lines.length} lines after the hook, the reel ${beats - 1} beats`);
  }
  const audio = resolveAudio(r.audio);
  const voice = [];
  if (audio.voiceoverEnabled) for (const [h] of r.hooks.entries()) {
    const run = beatsOf(r, h, audio);
    voice.push(...run.problems);
    for (const b of run.beats) if (b.voice && !b.voice.estimated && !existsSync(resolve(root, `public/audio/voice/${b.voice.key}.alignment.json`))) voice.push(`voice ${b.voice.key}: the alignment file is missing`);
  }
  problems.push(...audioProblems(audio, r.post, voice));
  for (const c of r.chapters) {
    if (c.steps.filter((s) => s.item).length > 4) problems.push(`"${c.heading}" has more than four items (the log runs into the caption area)`);
    if (c.steps.length > 5) problems.push(`"${c.heading}" has more than five steps`);
  }
  for (const card of [...(r.intro.items ?? []), ...r.chapters.flatMap((c) => c.steps.map((s) => s.item))].filter(Boolean)) {
    if (card.kind === 'screen' && !existsSync(resolve(root, 'public/marketing/screenshots', r.lang, card.shot))) problems.push(`missing capture ${r.lang}/${card.shot}`);
    if (card.kind === 'food') {
      const f = bls.get(card.bls);
      if (!f) { problems.push(`${card.name}: no BLS food ${card.bls}`); continue; }
      const kcal = Math.round((f.calories * card.grams) / 100), protein = Math.round((f.protein * card.grams) / 10) / 10;
      if (kcal !== card.kcal || protein !== card.protein) problems.push(`${card.name} ${card.grams} g: card says ${card.kcal} kcal/${card.protein} g, BLS gives ${kcal} kcal/${protein} g`);
    }
  }
  console.log(`${problems.length ? '✗' : '✓'} ${r.lang} ${r.id.padEnd(26)} ${seconds.toFixed(1).padStart(5)} s  ${r.category.padEnd(9)} info reel`);
  for (const p of problems) console.log(`    ${p}`);
  failures += problems.length;
}

// ── the music library: nothing in it without its licence, a category and its file ──
for (const t of MUSIC_LIBRARY) {
  const problems = [];
  if (!t.licence?.trim()) problems.push('no licence text');
  if (!t.source?.trim()) problems.push('no source');
  if (!MUSIC_CATEGORIES.includes(t.category)) problems.push(`unknown category "${t.category}"`);
  if (!existsSync(resolve(root, 'public', t.file))) problems.push(`${t.file} is missing`);
  if (problems.length || !t.commercialUse) console.log(`${problems.length ? '✗' : '·'} music ${t.id}${t.commercialUse ? '' : ': not cleared for commercial use (no video may use it)'}`);
  for (const p of problems) console.log(`    ${p}`);
  failures += problems.length;
}

console.log('');
if (noEnglish.length) console.log(`No English voice-over script yet for ${noEnglish.length} of ${REELS_DE.length} reels; switching one to en-GB is refused, not machine-translated.`);
for (const [lang, c] of Object.entries(counts)) {
  const n = Object.values(c).reduce((a, b) => a + b, 0);
  console.log(`Mix (${lang}, ${n} videos): ${Object.entries(c).map(([k, x]) => `${k} ${Math.round((x / n) * 100)}%`).join(' · ')} (plan: education 40 · product 30 · problem 20 · promo 10)`);
}
process.exit(failures ? 1 : 0);
