#!/usr/bin/env node
/**
 * Renders the videos in src/videos.ts to out/videos/<lang>/<id>.mp4 (1080x1920, 30 fps, H.264 + AAC),
 * and with --stills, a contact sheet of frames per video into out/qa/ for inspection.
 *
 *   node scripts/render.mjs                    every video in both languages, German first, first hook
 *   node scripts/render.mjs --lang de          German only (en: English only)
 *   node scripts/render.mjs protein-math       one video (comma-separate several; de-protein-math for one language)
 *   node scripts/render.mjs --variants         also every extra hook variant (id--h2, id--h3)
 *   node scripts/render.mjs --stills [ids]     QA frames only, no MP4
 *
 * REMOTION_BROWSER points at a Chrome headless shell; without it Remotion fetches its own.
 */
import { bundle } from '@remotion/bundler';
import { getCompositions, renderMedia, renderStill } from '@remotion/renderer';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const stills = args.includes('--stills');
const variants = args.includes('--variants');
const langAt = args.indexOf('--lang');
const lang = langAt >= 0 ? args[langAt + 1] : null;
const only = args.find((a, i) => !a.startsWith('--') && !(langAt >= 0 && i === langAt + 1))?.split(',');

if (!existsSync(resolve(root, 'public/audio/notify.wav'))) execFileSync('node', [resolve(root, 'scripts/make-audio.mjs')], { stdio: 'inherit' });

const browserExecutable = process.env.REMOTION_BROWSER || null;
console.log('Bundling…');
const serveUrl = await bundle({ entryPoint: resolve(root, 'src/index.ts'), publicDir: resolve(root, 'public') });
const all = await getCompositions(serveUrl, { browserExecutable });
const base = (id) => id.split('--')[0]; // de-protein-math--h2 -> de-protein-math
const comps = all.filter((c) => (variants || !c.id.includes('--h')) && (!lang || c.id.startsWith(`${lang}-`))
  && (!only || only.includes(base(c.id)) || only.includes(base(c.id).slice(3))));

for (const comp of comps) {
  if (stills) {
    const dir = resolve(root, 'out/qa', comp.id);
    mkdirSync(dir, { recursive: true });
    // Frame 0 (rule O1), then every 1.5 s, then the last frame.
    const frames = [0];
    for (let f = 45; f < comp.durationInFrames - 1; f += 45) frames.push(f);
    frames.push(comp.durationInFrames - 1);
    for (const frame of frames) {
      await renderStill({ composition: comp, serveUrl, frame, output: resolve(dir, `${String(frame).padStart(4, '0')}.jpg`), imageFormat: 'jpeg', jpegQuality: 70, scale: 0.4, browserExecutable });
    }
    console.log(`${comp.id}: ${frames.length} stills`);
    continue;
  }
  const output = resolve(root, 'out/videos', comp.id.slice(0, 2), `${comp.id.slice(3)}.mp4`);
  // The upload description travels with the file, so whoever posts it has the caption, link and hashtags.
  const post = comp.props.video.post;
  if (post) { mkdirSync(dirname(output), { recursive: true }); writeFileSync(output.replace(/\.mp4$/, '.txt'), `${post}\n`); }
  const started = Date.now();
  await renderMedia({
    composition: comp, serveUrl, codec: 'h264', outputLocation: output, browserExecutable, concurrency: 4,
    crf: 20, audioCodec: 'aac', audioBitrate: '192k', pixelFormat: 'yuv420p', // what TikTok/Reels/Shorts ingest without re-encode surprises
    imageFormat: 'png', // JPEG frames make ffmpeg write full-range yuvj420p, whatever pixelFormat says
  });
  console.log(`${comp.id}: ${(comp.durationInFrames / comp.fps).toFixed(1)} s rendered in ${((Date.now() - started) / 1000).toFixed(0)} s`);
}
