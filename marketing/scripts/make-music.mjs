#!/usr/bin/env node
/**
 * The music library (src/audio/music-library.json; docs/marketing/video-engine.md §16). A track
 * gets in two ways, and either way with its licence written beside it; qa.mjs refuses any video
 * whose track has no licence, isn't cleared for commercial use, or whose file is missing.
 *
 *   node scripts/make-music.mjs list
 *   node scripts/make-music.mjs add <file> --id <id> --name "<name>" --category <category> \
 *        --source "<where it came from>" --licence "<licence text or name + where it is kept>" \
 *        [--licence-url <url>] [--attribution "<credit the licence requires>"] [--commercial]
 *        A track you bought or licensed: normalised to -16 LUFS into public/audio/music/<id>.mp3.
 *        --commercial only once you have read the licence and it allows commercial use.
 *   node scripts/make-music.mjs generate --id <id> --category <category> --prompt "<prompt>" [--seconds 30]
 *        ElevenLabs Music (POST /v1/music). Needs ELEVENLABS_API_KEY; without it, prints the request.
 *        The entry is written with commercialUse false: the Eleven Music terms grant commercial use
 *        per plan, so the owner reads them for the account's plan and flips it (and adds attribution
 *        if the plan requires it).
 *   node scripts/make-music.mjs preview <id> [--seconds 30] [--volume 0.35]
 *        The track alone with the composition's fades and volume: out/preview/<id>.music.wav, plus its loudness.
 */
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { API_KEY, elevenlabs, ffmpeg, loadSrc, logUsage, loudness, loudnorm, root, seconds } from './lib/audio.mjs';

const [cmd, ...args] = process.argv.slice(2);
const flag = (name) => { const i = args.indexOf(`--${name}`); return i >= 0 ? args[i + 1] : undefined; };
const LIB = resolve(root, 'src/audio/music-library.json');
const library = JSON.parse(readFileSync(LIB, 'utf8'));
const { MUSIC_CATEGORIES, FADE } = await loadSrc("export { MUSIC_CATEGORIES } from './audio/config'; export { FADE } from './audio/mix';");
const MUSIC_TERMS = 'https://elevenlabs.io/eleven-music-model-specific-terms';
const save = () => writeFileSync(LIB, `${JSON.stringify(library, null, 1)}\n`);
const fail = (msg) => { console.error(msg); process.exit(1); };

function newEntry() {
  const id = flag('id'), category = flag('category');
  if (!id || !/^[a-z0-9-]+$/.test(id)) fail('--id: lower-case letters, digits and dashes');
  if (library.some((t) => t.id === id)) fail(`"${id}" is already in the library; pick another id (a changed track is a new track)`);
  if (!MUSIC_CATEGORIES.includes(category)) fail(`--category: one of ${MUSIC_CATEGORIES.join(', ')}`);
  mkdirSync(resolve(root, 'public/audio/music'), { recursive: true });
  return { id, category, file: `audio/music/${id}.mp3`, path: resolve(root, `public/audio/music/${id}.mp3`) };
}

if (cmd === 'list') {
  for (const t of library) console.log(`${t.commercialUse ? '✓' : '✗'} ${t.id.padEnd(16)} ${t.category.padEnd(21)} ${String(t.seconds).padStart(4)} s  ${t.autoSelect === false ? '(by id only) ' : ''}${t.name}\n    source: ${t.source}\n    licence: ${t.licence}${t.licenceUrl ? ` <${t.licenceUrl}>` : ''}${t.attribution ? `\n    credit: ${t.attribution}` : ''}`);
} else if (cmd === 'add') {
  const file = args[0];
  if (!file || !existsSync(file)) fail('add <file>: the audio file to add');
  if (!flag('name') || !flag('source') || !flag('licence')) fail('--name, --source and --licence are required: no track goes in without its licence');
  const e = newEntry();
  loudnorm(file, e.path, { channels: 2, bitrate: '192k' });
  library.push({ id: e.id, name: flag('name'), category: e.category, file: e.file, seconds: Math.round(seconds(e.path) * 10) / 10, source: flag('source'), licence: flag('licence'),
    ...(flag('licence-url') && { licenceUrl: flag('licence-url') }), commercialUse: args.includes('--commercial'), ...(flag('attribution') && { attribution: flag('attribution') }) });
  save();
  console.log(`added ${e.id} → ${e.file}${args.includes('--commercial') ? '' : '\n(not cleared for commercial use: set commercialUse to true in music-library.json once the licence allows it)'}`);
} else if (cmd === 'generate') {
  const prompt = flag('prompt'), secs = Number(flag('seconds') ?? 30);
  if (!prompt) fail('--prompt: what the music should be (no artist names, song titles or lyrics: the Music terms forbid them)');
  const e = newEntry();
  // unverified against docs: body fields from the official SDK (2.80.0) serializers; the docs pages were unreachable when this was written
  const body = { prompt, music_length_ms: Math.round(secs * 1000), force_instrumental: true };
  console.log(`POST /v1/music ${JSON.stringify(body)}\n→ ${e.file} (${e.category})\ncost: billed per the plan's music credits, see https://elevenlabs.io/pricing/api`);
  if (!API_KEY) { console.log('\nELEVENLABS_API_KEY is not set: nothing generated (dry run).'); process.exit(0); }
  const { res, requestId } = await elevenlabs('/v1/music', { query: { output_format: 'mp3_44100_128' }, body });
  const raw = `${e.path}.raw.mp3`;
  writeFileSync(raw, Buffer.from(await res.arrayBuffer())); // unverified against docs: the SDK returns the audio as a binary stream
  logUsage({ kind: 'music', id: e.id, promptCharacters: prompt.length, seconds: secs, requestId });
  loudnorm(raw, e.path, { channels: 2, bitrate: '192k' });
  rmSync(raw, { force: true });
  library.push({ id: e.id, name: `${prompt.slice(0, 60)} (Eleven Music)`, category: e.category, file: e.file, seconds: Math.round(seconds(e.path) * 10) / 10,
    source: `ElevenLabs Music API (POST /v1/music), request ${requestId ?? 'id not returned'}, prompt: ${prompt}`,
    licence: 'Eleven Music output, licensed under the Eleven Music terms for the plan the account held when it was generated.',
    licenceUrl: MUSIC_TERMS, commercialUse: false,
    note: `read ${MUSIC_TERMS} for the account's plan; set commercialUse true (and attribution, if the plan requires a credit) only if it allows this use` });
  save();
  console.log(`generated ${e.id}; not cleared for commercial use until the terms are checked (see its note)`);
} else if (cmd === 'preview') {
  const t = library.find((x) => x.id === args[0]);
  if (!t) fail(`No track "${args[0]}". node scripts/make-music.mjs list`);
  const src = resolve(root, 'public', t.file);
  if (!existsSync(src)) fail(`${t.file} is missing${t.file.startsWith('audio/music/') ? '' : ' (node scripts/make-audio.mjs writes the synthesised beds)'}`);
  const secs = Number(flag('seconds') ?? 30), vol = Number(flag('volume') ?? 0.35);
  const out = resolve(root, 'out/preview', `${t.id}.music.wav`);
  mkdirSync(resolve(root, 'out/preview'), { recursive: true });
  ffmpeg(['-y', '-stream_loop', '-1', '-i', src, '-t', String(secs), '-af', `volume=${vol},afade=t=in:d=${FADE.in / 30},afade=t=out:st=${secs - FADE.out / 30}:d=${FADE.out / 30}`, out]);
  const l = loudness(out);
  console.log(`${out}\n${secs} s at volume ${vol}: ${l.lufs} LUFS, true peak ${l.truePeak} dBTP (unducked: under a voice it sits ~10 dB lower)`);
} else {
  fail('node scripts/make-music.mjs list | add <file> … | generate … | preview <id>   (see the header of this file)');
}
