#!/usr/bin/env node
/**
 * Narration for the info reels (src/info/reels.de.ts): one MP3 per spoken line in
 * public/voice/<key>.mp3, its length in src/info/voice-manifest.json (the timeline reads it),
 * and a recording script per reel in voice/SCRIPT.de.md.
 *
 * A file that already exists is kept, so a line someone has recorded (a real voice, which is
 * what a creator post has) replaces the placeholder simply by being saved under the same name.
 * Missing lines are synthesised with Piper and the CC0 "Thorsten (low)" German voice, a
 * placeholder: 16 kHz and audibly synthetic. Change a line's text and it gets a new key.
 *
 * Needs: python3 -m pip install piper-tts, and PIPER_MODEL pointing at de-thorsten-low.onnx
 * (from github.com/rhasspy/piper/releases/download/v0.0.2/voice-de-thorsten-low.tar.gz).
 * Usage: node scripts/make-voice.mjs   (--force re-synthesises every line that has no recording)
 */
import { build } from 'esbuild';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const model = process.env.PIPER_MODEL ?? '/opt/tools/tts/de-thorsten-low.onnx';
const out = resolve(root, 'public/voice');
const manifestPath = resolve(root, 'src/info/voice-manifest.json');
mkdirSync(out, { recursive: true });

const bundled = await build({
  stdin: { contents: "export { REELS_DE } from './reels.de'; export { voiceKey, stripMarks } from './timeline';", resolveDir: resolve(root, 'src/info'), loader: 'ts' },
  bundle: true, format: 'esm', write: false, platform: 'node', loader: { '.json': 'json' },
});
const { REELS_DE, voiceKey, stripMarks } = await import(`data:text/javascript;base64,${Buffer.from(bundled.outputFiles[0].text).toString('base64')}`);

const manifest = {};
let script = '# Voice-over script (German info reels)\n\nEach line is one file in `marketing/public/voice/`. Record a line, save it as that name (MP3), run `node scripts/make-voice.mjs`, render again: the timing follows the recording.\n';
for (const reel of REELS_DE.filter((r) => !r.silent)) {
  const lines = [reel.intro.vo, ...reel.hooks.map(stripMarks), ...reel.chapters.flatMap((c) => c.steps.map((s) => s.vo)), reel.outro.vo];
  script += `\n## ${reel.id}: ${reel.title}\n\n| File | Line |\n|---|---|\n`;
  for (const [i, text] of lines.entries()) {
    const key = voiceKey(reel.lang, text);
    const mp3 = resolve(out, `${key}.mp3`);
    if (!existsSync(mp3)) {
      if (!existsSync(model)) { console.error(`No recording for "${text}" and no Piper model at ${model}.`); process.exit(1); }
      const wav = mp3.replace(/\.mp3$/, '.wav');
      // A little faster than the model's default: explainer pace, not audiobook pace.
      execFileSync('python3', ['-m', 'piper', '-m', model, '--length-scale', '0.92', '-f', wav], { input: text, stdio: ['pipe', 'ignore', 'ignore'] });
      // Mono, light compression and a loudness that sits above the bed (-16 LUFS).
      execFileSync('ffmpeg', ['-loglevel', 'error', '-y', '-i', wav, '-af', 'highpass=f=80,acompressor=threshold=-18dB:ratio=3,loudnorm=I=-16:TP=-2', '-ar', '44100', '-ac', '1', '-b:a', '96k', mp3]);
      execFileSync('rm', [wav]);
      console.log(`made ${key}.mp3  ${text}`);
    }
    manifest[key] = Number(execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', mp3]).toString().trim());
    const role = i === 0 ? 'intro' : i <= reel.hooks.length ? `hook ${i}` : i === lines.length - 1 ? 'outro' : 'step';
    script += `| \`${key}.mp3\` | ${role}: ${text} |\n`;
  }
}
const before = existsSync(manifestPath) ? readFileSync(manifestPath, 'utf8') : '';
const after = `${JSON.stringify(manifest, null, 1)}\n`;
if (before !== after) writeFileSync(manifestPath, after);
mkdirSync(resolve(root, 'voice'), { recursive: true });
writeFileSync(resolve(root, 'voice/SCRIPT.de.md'), script);
console.log(`${Object.keys(manifest).length} lines in the manifest; script in voice/SCRIPT.de.md`);
