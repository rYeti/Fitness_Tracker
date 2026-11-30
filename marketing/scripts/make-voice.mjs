#!/usr/bin/env node
/**
 * Voice-over for the info reels, from the scripts in src/info/narration.<lang>.ts, through
 * ElevenLabs' text-to-speech with timestamps (docs/marketing/video-engine.md §16).
 *
 * Each line becomes public/audio/voice/<key>.mp3 (two-pass loudnorm to -16 LUFS) and
 * <key>.alignment.json (the API's character alignment, as returned), and its length and word
 * timings go into src/audio/voice-manifest.json, which the compositions read. The key is a hash
 * of what decides the audio (spoken text, voice id, model, voice settings, format), so a line
 * that already exists is never requested again, and a changed line is a new file.
 *
 * Without ELEVENLABS_API_KEY it generates nothing: it lists what it would send (text, key,
 * characters, a cost estimate) and exits 0. The voice itself is never estimated in a render.
 *
 *   node scripts/make-voice.mjs                  reels whose config has the voice-over on
 *   node scripts/make-voice.mjs sonntag-checkins  chosen reels (comma-separated), even if off
 *   node scripts/make-voice.mjs --all             every reel with a script
 *     --lang de|en   the script language (default: each reel's config)
 *     --profile p    premium-male | energetic-female | conversational (default: each reel's config)
 *   node scripts/make-voice.mjs --preview <reel> [--hook 2] [--profile p]
 *                  the narration alone, laid out on the reel's timeline: out/preview/<reel>.voice.wav
 */
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { API_KEY, elevenlabs, ffmpeg, loadSrc, logUsage, loudness, loudnorm, root, seconds } from './lib/audio.mjs';

const args = process.argv.slice(2);
const flag = (name) => { const i = args.indexOf(`--${name}`); return i >= 0 ? args[i + 1] : undefined; };
const positional = args.filter((a, i) => !a.startsWith('--') && !args[i - 1]?.match(/^--(lang|profile|preview|hook)$/));

const S = await loadSrc(`
  export { REELS_DE } from './info/reels.de';
  export { beatsOf, SCRIPTS, VOICE_LEAD } from './info/timeline';
  export { resolveAudio, langOf, VOICES, TTS_MODEL, TTS_FORMAT } from './audio/config';
  export { tokensOf, spokenOf, requestOf, cacheKey, wordsFromAlignment, alignmentProblem } from './audio/speech';
`);
const VOICE_DIR = resolve(root, 'public/audio/voice');
const MANIFEST = resolve(root, 'src/audio/voice-manifest.json');
// unverified against docs: USD per 1,000 characters for multilingual v2, from search-result snippets of elevenlabs.io/pricing/api (Nov 2026: $0.10; one cached copy said $0.08)
const PRICE_PER_1K = 0.1;
mkdirSync(VOICE_DIR, { recursive: true });

// The manifest is derived from the alignment files, so a lost or stale manifest is rebuilt here, free.
const manifest = JSON.parse(readFileSync(MANIFEST, 'utf8'));
for (const f of readdirSync(VOICE_DIR).filter((n) => n.endsWith('.alignment.json'))) {
  const key = f.replace('.alignment.json', '');
  if (!manifest[key] && existsSync(resolve(VOICE_DIR, `${key}.mp3`))) {
    manifest[key] = { seconds: seconds(resolve(VOICE_DIR, `${key}.mp3`)), words: S.wordsFromAlignment(JSON.parse(readFileSync(resolve(VOICE_DIR, f), 'utf8')).alignment) };
  }
}
const saveManifest = () => writeFileSync(MANIFEST, `${JSON.stringify(Object.fromEntries(Object.entries(manifest).sort()), null, 1)}\n`);
saveManifest();

const configFor = (reel) => {
  const c = { ...S.resolveAudio(reel.audio), voiceoverEnabled: true };
  if (flag('lang')) c.language = flag('lang') === 'en' ? 'en-GB' : 'de-DE';
  if (flag('profile')) c.voiceProfile = flag('profile');
  if (!S.VOICES[c.voiceProfile]) { console.error(`Unknown profile "${c.voiceProfile}".`); process.exit(1); }
  return c;
};

// ── preview: the narration alone, where the reel would play it ──
if (flag('preview')) {
  const reel = S.REELS_DE.find((r) => r.id === flag('preview'));
  if (!reel) { console.error(`No reel "${flag('preview')}".`); process.exit(1); }
  const { beats, total, problems } = S.beatsOf(reel, Number(flag('hook') ?? 1) - 1, configFor(reel));
  for (const b of beats) console.log(`${(b.at / 30).toFixed(2).padStart(6)} s  ${b.voice ? (b.voice.estimated ? 'estimated' : b.voice.key) : '(no line)'}  ${b.voice?.tokens.map((t) => t.text).join(' ') ?? ''}`);
  const cues = beats.filter((b) => b.voice && !b.voice.estimated);
  if (!cues.length) { console.error(`\nNothing to play: ${[...new Set(problems)][0] ?? 'no audio'}.`); process.exit(1); }
  const out = resolve(root, 'out/preview', `${reel.id}.voice.wav`);
  mkdirSync(resolve(root, 'out/preview'), { recursive: true });
  const filter = cues.map((b, i) => `[${i}]adelay=${Math.round(((b.at + S.VOICE_LEAD) / 30) * 1000)}:all=1[a${i}]`).join(';')
    + `;${cues.map((_, i) => `[a${i}]`).join('')}amix=inputs=${cues.length}:normalize=0,apad,atrim=0:${(total / 30).toFixed(3)}`;
  ffmpeg(['-y', ...cues.flatMap((b) => ['-i', resolve(VOICE_DIR, `${b.voice.key}.mp3`)]), '-filter_complex', filter, out]);
  const l = loudness(out);
  console.log(`\n${out}\n${(total / 30).toFixed(1)} s, ${l.lufs} LUFS, true peak ${l.truePeak} dBTP${problems.length ? `\nstill missing: ${[...new Set(problems)].join('; ')}` : ''}`);
  process.exit(0);
}

// ── which lines ──
const all = args.includes('--all');
const ids = positional.flatMap((a) => a.split(','));
const reels = S.REELS_DE.filter((r) => (ids.length ? ids.includes(r.id) : all || S.resolveAudio(r.audio).voiceoverEnabled));
const unknown = ids.filter((id) => !S.REELS_DE.some((r) => r.id === id));
if (unknown.length) { console.error(`No reel: ${unknown.join(', ')}`); process.exit(1); }

const jobs = new Map(); // key -> job; a line shared by reels or hook variants is one request
const notes = [];
for (const reel of reels) {
  const config = configFor(reel);
  const lang = S.langOf(config);
  const script = S.SCRIPTS[lang][reel.id];
  if (!script) { notes.push(`${reel.id}: no ${lang === 'en' ? 'English' : 'German'} script yet (src/info/narration.${lang}.ts)`); continue; }
  const voice = S.VOICES[config.voiceProfile];
  if (!voice.voiceId[lang]) notes.push(`${config.voiceProfile}: no ${lang} voice chosen (src/audio/config.ts, VOICES)`);
  for (const [i, line] of [...script.hooks.map((h, n) => [`hook ${n + 1}`, h]), ...script.lines.map((l, n) => [`line ${n + 1}`, l])].filter(([, l]) => l)) {
    const tokens = S.tokensOf(line, lang);
    const spoken = S.spokenOf(tokens);
    const request = S.requestOf(spoken, voice.voiceId[lang], voice.settings);
    const key = S.cacheKey(request);
    const cached = manifest[key] && existsSync(resolve(VOICE_DIR, `${key}.mp3`));
    if (!jobs.has(key)) jobs.set(key, { key, reel: reel.id, at: i, line, tokens, spoken, request, profile: config.voiceProfile, cached });
  }
}

const todo = [...jobs.values()].filter((j) => !j.cached);
for (const j of jobs.values()) console.log(`${j.cached ? 'cached ' : 'needed '} ${j.key}  ${String(j.spoken.length).padStart(3)} ch  ${j.reel} ${j.at} [${j.profile}]  ${j.spoken}`);
const chars = todo.reduce((n, j) => n + j.spoken.length, 0);
console.log(`\n${jobs.size} lines, ${jobs.size - todo.length} cached, ${todo.length} to generate: ${chars} characters ≈ $${((chars / 1000) * PRICE_PER_1K).toFixed(2)} at $${PRICE_PER_1K}/1k (unverified, see video-engine.md §16)`);
for (const n of new Set(notes)) console.log(`note: ${n}`);
if (!jobs.size && !ids.length && !all) console.log('No reel has its voice-over on. Name reels, or pass --all to price every script.');
if (!todo.length) process.exit(0);
if (!API_KEY) { console.log('\nELEVENLABS_API_KEY is not set: nothing generated (dry run).'); process.exit(0); }
const voiceless = todo.find((j) => !j.request.voiceId);
if (voiceless) { console.error(`\nNo voice id for "${voiceless.profile}": choose one in the ElevenLabs voice library and set it in src/audio/config.ts.`); process.exit(1); }

// ── generate ──
let failed = 0;
for (const j of todo) {
  const mp3 = resolve(VOICE_DIR, `${j.key}.mp3`);
  const raw = `${mp3}.raw.mp3`;
  try {
    const [stability, similarity_boost, style, use_speaker_boost, speed] = j.request.settings;
    const { res, requestId } = await elevenlabs(`/v1/text-to-speech/${j.request.voiceId}/with-timestamps`, {
      query: { output_format: j.request.format },
      body: { text: j.spoken, model_id: j.request.modelId, voice_settings: { stability, similarity_boost, style, use_speaker_boost, speed } },
    });
    // { audio_base64, alignment: { characters, character_start_times_seconds, character_end_times_seconds }, normalized_alignment }:
    // the response of POST /v1/text-to-speech/{voice_id}/with-timestamps in the API's own OpenAPI spec (api.elevenlabs.io/openapi.json, 30 Nov 2026)
    const data = await res.json();
    logUsage({ kind: 'tts', key: j.key, characters: j.spoken.length, requestId, model: j.request.modelId, voiceId: j.request.voiceId, profile: j.profile, reel: j.reel });
    writeFileSync(raw, Buffer.from(data.audio_base64, 'base64'));
    loudnorm(raw, mp3);
    writeFileSync(resolve(VOICE_DIR, `${j.key}.alignment.json`), `${JSON.stringify({ text: j.spoken, request: j.request, requestId, alignment: data.alignment, normalized_alignment: data.normalized_alignment }, null, 1)}\n`);
    const entry = { seconds: seconds(mp3), words: S.wordsFromAlignment(data.alignment) };
    const problem = S.alignmentProblem(entry.words, j.tokens, entry.seconds);
    manifest[j.key] = entry;
    saveManifest();
    console.log(`made ${j.key}  ${entry.seconds.toFixed(2)} s${problem ? `  ALIGNMENT: ${problem}` : ''}`);
    if (problem) failed++;
  } catch (e) {
    console.error(`failed ${j.key} (${j.reel} ${j.at}): ${e.message}`);
    failed++;
    // A refusal of the account (key, plan, credits) refuses every line the same way: stop at the first.
    if (/^ElevenLabs (401|402|403|429) /.test(e.message)) { console.error(`stopped: the account refused the request; ${todo.length - todo.indexOf(j) - 1} lines not sent.`); break; }
  } finally {
    rmSync(raw, { force: true });
  }
}
process.exit(failed ? 1 : 0);
