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
 * Usage: npm run qa
 */
import { build } from 'esbuild';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const out = await build({
  stdin: { contents: "export { VIDEOS } from './videos'; export { timeline, sceneSeconds } from './timing'; export { REELS_DE } from './info/reels.de'; export { beatsOf, stripMarks, voiceKey } from './info/timeline';", resolveDir: resolve(root, 'src'), loader: 'ts' },
  bundle: true, format: 'esm', write: false, platform: 'node', loader: { '.json': 'json' },
});
const { VIDEOS, timeline, sceneSeconds, REELS_DE, beatsOf, stripMarks, voiceKey } = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`);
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
  console.log(`${problems.length ? '✗' : '✓'} ${v.lang} ${v.id.padEnd(26)} ${seconds.toFixed(1).padStart(5)} s  ${v.category.padEnd(9)} ${v.tempo}`);
  for (const p of problems) console.log(`    ${p}`);
  failures += problems.length;
}

// ── Info reels (src/info/): the German set ──
// The food cards' numbers are the app's BLS data, recomputed here from the same file.
const bls = new Map(JSON.parse(readFileSync(resolve(root, '../fittnes_tracker/assets/data/verified_foods_de.json'), 'utf8')).foods.map((f) => [f.sourceCode, f]));
const manifest = JSON.parse(readFileSync(resolve(root, 'src/info/voice-manifest.json'), 'utf8'));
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
  const lines = [r.intro.vo, ...r.hooks.map(stripMarks), ...r.chapters.flatMap((c) => c.steps.map((s) => s.vo)), r.outro.vo];
  const unvoiced = lines.filter((l) => manifest[voiceKey(r.lang, l)] === undefined).length;
  if (unvoiced && !r.silent) problems.push(`${unvoiced} narration line(s) have no audio: run node scripts/make-voice.mjs`);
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

console.log('');
for (const [lang, c] of Object.entries(counts)) {
  const n = Object.values(c).reduce((a, b) => a + b, 0);
  console.log(`Mix (${lang}, ${n} videos): ${Object.entries(c).map(([k, x]) => `${k} ${Math.round((x / n) * 100)}%`).join(' · ')} (plan: education 40 · product 30 · problem 20 · promo 10)`);
}
process.exit(failures ? 1 : 0);
