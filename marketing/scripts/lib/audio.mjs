/**
 * What the audio scripts share: loading the TypeScript sources (compiled with the esbuild Remotion
 * installs, so a script reads exactly what the compositions render), the ElevenLabs call, the
 * usage log, and ffmpeg's loudness tools.
 */
import { build } from 'esbuild';
import { execFileSync, spawnSync } from 'node:child_process';
import { appendFileSync, existsSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');

/** Imports from src/ (`contents` is an ES module re-exporting what's needed, paths relative to src/). */
export async function loadSrc(contents) {
  const out = await build({ stdin: { contents, resolveDir: resolve(root, 'src'), loader: 'ts' }, bundle: true, format: 'esm', write: false, platform: 'node', loader: { '.json': 'json' } });
  // rethrown without its stack, which would print the whole bundle as a data: URL
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`).catch((e) => { throw new Error(e.message); });
}

/** Read from the environment only; never written anywhere. */
export const API_KEY = process.env.ELEVENLABS_API_KEY || '';
const API = 'https://api.elevenlabs.io';

/** One ElevenLabs request. Throws with the API's own message on a refusal. */
export async function elevenlabs(path, { query = {}, body }) {
  const res = await fetch(`${API}${path}?${new URLSearchParams(query)}`, {
    method: 'POST', headers: { 'xi-api-key': API_KEY, 'content-type': 'application/json' }, body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`ElevenLabs ${res.status} on ${path}: ${(await res.text()).slice(0, 500)}`);
  // Checked live (30 Nov 2026): the API answers with the request id in `x-trace-id` (on 200s and errors
  // alike; an error body repeats it as `detail.request_id`). It sends neither `request-id` nor `x-request-id`.
  return { res, requestId: res.headers.get('x-trace-id') ?? null };
}

/** One line per paid request: what was sent, how many characters, the request id, when. */
export function logUsage(entry) {
  appendFileSync(resolve(root, 'audio-usage.jsonl'), `${JSON.stringify({ date: new Date().toISOString(), ...entry })}\n`);
}

export const ffmpeg = (args) => execFileSync('ffmpeg', ['-hide_banner', '-nostdin', '-loglevel', 'error', ...args], { stdio: ['ignore', 'pipe', 'pipe'] });

/** Runs ffmpeg for its analysis, which it prints on stderr. */
export function ffmpegLog(args) {
  const r = spawnSync('ffmpeg', ['-hide_banner', '-nostdin', '-nostats', ...args], { encoding: 'utf8' });
  if (r.status !== 0) throw new Error(r.stderr.split('\n').slice(-5).join('\n'));
  return r.stderr;
}

export const seconds = (file) => Number(execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', file]).toString().trim());

/**
 * Two-pass, linear loudnorm: measure, then apply one gain, so speech isn't pumped by the dynamic
 * mode a single pass falls back to. Every generated file lands at the same loudness, which is what
 * lets the composition play the voice at 1 and the music at a plain volume.
 */
export function loudnorm(input, output, { I = -16, TP = -1.5, LRA = 11, channels = 1, bitrate = '128k' } = {}) {
  if (!existsSync(input)) throw new Error(`no such file: ${input}`);
  const target = `I=${I}:TP=${TP}:LRA=${LRA}`;
  const log = ffmpegLog(['-i', input, '-af', `loudnorm=${target}:print_format=json`, '-f', 'null', '-']);
  const m = JSON.parse(log.slice(log.lastIndexOf('{'), log.lastIndexOf('}') + 1));
  ffmpeg(['-y', '-i', input, '-af', `loudnorm=${target}:measured_I=${m.input_i}:measured_TP=${m.input_tp}:measured_LRA=${m.input_lra}:measured_thresh=${m.input_thresh}:offset=${m.target_offset}:linear=true`,
    '-ar', '44100', '-ac', String(channels), '-b:a', bitrate, output]);
}

/** Integrated loudness (LUFS), true peak (dBTP) and sample peak (dB) of a file: EBU R128 and volumedetect. */
export function loudness(file) {
  const log = ffmpegLog(['-i', file, '-af', 'ebur128=peak=true,volumedetect', '-f', 'null', '-']);
  const summary = log.slice(log.lastIndexOf('Summary:'));
  const num = (text, re) => Number(text.match(re)?.[1] ?? NaN);
  return { lufs: num(summary, /I:\s+(-?[\d.]+|-inf) LUFS/), truePeak: num(summary, /True peak:\s+Peak:\s+(-?[\d.]+|-inf) dBFS/), maxVolume: num(log, /max_volume: (-?[\d.]+|-inf) dB/) };
}

/** RMS level (dBFS) of `length` seconds of a file starting at `from`: how loud its first and last moments are. */
export function rmsAt(file, from, length) {
  const log = ffmpegLog(['-ss', String(Math.max(0, from)), '-t', String(length), '-i', file, '-af', 'astats=measure_perchannel=none', '-f', 'null', '-']);
  const m = log.match(/RMS level dB: (-?[\d.]+|-inf)/);
  return m ? (m[1] === '-inf' ? -Infinity : Number(m[1])) : -Infinity;
}
