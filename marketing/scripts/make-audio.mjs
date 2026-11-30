#!/usr/bin/env node
/**
 * Synthesises the sound effects (and the English set's three music beds) into public/audio/.
 * Made here, from oscillators and noise, so every sound is ours to publish:
 * no licence, no attribution, no third-party track that a platform could mute.
 * Effects: pop (a line lands), clank (a plate, a turn), ding (a punchline), whoosh (a cut),
 * click (a UI tap), impact (a weight set down), notify (a message arriving). They mark the beats
 * that matter, never every animation (docs/marketing/video-engine.md §16). The beds are entries
 * in src/audio/music-library.json, picked only by id (§14).
 *
 * Deterministic: a seeded noise generator, so a rerun writes identical files.
 * Usage: node scripts/make-audio.mjs
 */
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const OUT = resolve(dirname(fileURLToPath(import.meta.url)), '../public/audio');
const SR = 44100;
let seed = 1;
const noise = () => { seed = (seed * 16807) % 2147483647; return (seed / 2147483647) * 2 - 1; };

// drive > 0 saturates softly (tanh) before normalising: a denser, louder bed that still
// peaks below 0 dBFS, so the mix lands near the -14 LUFS the platforms normalise to.
function wav(name, samples, drive = 0) {
  if (drive) samples = samples.map((x) => Math.tanh(x * drive));
  let peak = 0;
  for (const s of samples) peak = Math.max(peak, Math.abs(s));
  const gain = peak > 0 ? 0.89 / peak : 1; // -1 dBFS
  const buf = Buffer.alloc(44 + samples.length * 2);
  buf.write('RIFF', 0); buf.writeUInt32LE(36 + samples.length * 2, 4); buf.write('WAVE', 8);
  buf.write('fmt ', 12); buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(1, 22);
  buf.writeUInt32LE(SR, 24); buf.writeUInt32LE(SR * 2, 28); buf.writeUInt16LE(2, 32); buf.writeUInt16LE(16, 34);
  buf.write('data', 36); buf.writeUInt32LE(samples.length * 2, 40);
  samples.forEach((s, i) => buf.writeInt16LE(Math.round(Math.max(-1, Math.min(1, s * gain)) * 32767), 44 + i * 2));
  writeFileSync(resolve(OUT, `${name}.wav`), buf);
  console.log(`${name}.wav  ${(samples.length / SR).toFixed(1)} s`);
}

const add = (out, at, src, vol = 1) => { const o = Math.round(at * SR); for (let i = 0; i < src.length && o + i < out.length; i++) out[o + i] += src[i] * vol; };
const env = (n, attack, decay) => Float32Array.from({ length: n }, (_, i) => { const t = i / SR; return t < attack ? t / attack : Math.exp(-(t - attack) / decay); });

function kick() {
  const n = SR * 0.45, out = new Float32Array(n); let ph = 0;
  for (let i = 0; i < n; i++) { const t = i / SR; ph += 2 * Math.PI * (45 + 110 * Math.exp(-t * 28)) / SR; out[i] = Math.sin(ph) * Math.exp(-t * 7); }
  return out;
}
function hat(len = 0.06) {
  const n = SR * len, out = new Float32Array(n); let prev = 0;
  for (let i = 0; i < n; i++) { const x = noise(); out[i] = (x - prev) * Math.exp(-i / SR * 70); prev = x; }
  return out;
}
function clap() {
  const n = SR * 0.25, out = new Float32Array(n); let lp = 0;
  for (let i = 0; i < n; i++) { const t = i / SR; lp += 0.5 * (noise() - lp); const bursts = t < 0.03 ? (Math.floor(t * 300) % 2 ? 1 : 0.4) : 1; out[i] = lp * bursts * Math.exp(-t * 18); }
  return out;
}
function tone(freq, len, { wave = 'saw', attack = 0.01, decay = 0.4, cutoff = 1 } = {}) {
  const n = Math.round(SR * len), out = new Float32Array(n), e = env(n, attack, decay); let ph = 0, lp = 0;
  for (let i = 0; i < n; i++) {
    ph = (ph + freq / SR) % 1;
    const raw = wave === 'saw' ? 2 * ph - 1 : wave === 'square' ? (ph < 0.5 ? 1 : -1) : Math.sin(2 * Math.PI * ph);
    lp += cutoff * (raw - lp); out[i] = lp * e[i];
  }
  return out;
}
function pad(freqs, len) {
  const n = Math.round(SR * len), out = new Float32Array(n);
  for (const f of freqs) for (const d of [-0.004, 0.004]) {
    let ph = 0;
    for (let i = 0; i < n; i++) { ph += 2 * Math.PI * f * (1 + d) / SR; const t = i / SR; out[i] += Math.sin(ph) * Math.min(1, t / 0.6) * Math.min(1, (len - t) / 0.4); }
  }
  return out;
}

// A minor, F, C, G: a progression that suits a training clip without sounding like any one song.
const CHORDS = [[220, 261.6, 329.6], [174.6, 220, 261.6], [130.8, 196, 261.6], [196, 246.9, 293.7]];

function bed({ bpm, seconds, drums, clapOn, bassWave, padVol, hatVol }) {
  const out = new Float32Array(SR * seconds), beat = 60 / bpm, bar = beat * 4;
  for (let b = 0; b * bar < seconds; b++) {
    const chord = CHORDS[b % 4], t0 = b * bar;
    add(out, t0, pad(chord, bar), padVol);
    for (let q = 0; q < 8; q++) add(out, t0 + q * beat / 2, tone(chord[0] / 2, beat * 0.45, { wave: bassWave, decay: 0.18, cutoff: 0.08 }), 0.32);
    if (!drums) continue;
    for (let q = 0; q < 4; q++) {
      add(out, t0 + q * beat, kick(), 0.9);
      add(out, t0 + q * beat + beat / 2, hat(), hatVol);
      if (clapOn && (q === 1 || q === 3)) add(out, t0 + q * beat, clap(), 0.35);
    }
    if (b % 4 === 3) for (let s = 0; s < 4; s++) add(out, t0 + 3 * beat + s * beat / 4, hat(0.04), hatVol * 0.8); // fill into the next phrase
  }
  return out;
}

function pop() {
  const n = SR * 0.14, out = new Float32Array(n); let ph = 0;
  for (let i = 0; i < n; i++) { const t = i / SR; ph += 2 * Math.PI * (1200 - 700 * t / 0.14) / SR; out[i] = Math.sin(ph) * Math.exp(-t * 30); }
  return out;
}

/** Filtered noise swept up then down: the swish under a wipe between parts. */
function whoosh() {
  const len = 0.45, n = SR * len, out = new Float32Array(n); let lp = 0;
  for (let i = 0; i < n; i++) {
    const t = i / len / SR, env = Math.sin(Math.PI * t) ** 2, cut = 0.04 + 0.5 * Math.sin(Math.PI * t);
    lp += cut * (noise() - lp); out[i] = lp * env * 3;
  }
  return out;
}
/** Two bright partials ringing out: the ding under a part's punchline. */
function ding() {
  const n = SR * 0.7, out = new Float32Array(n);
  for (let i = 0; i < n; i++) { const t = i / SR; out[i] = (Math.sin(2 * Math.PI * 1318.5 * t) + 0.5 * Math.sin(2 * Math.PI * 2637 * t)) * Math.exp(-t * 6) * Math.min(1, t * 400); }
  return out;
}

/** A plate sliding onto a bar: a short metallic knock (inharmonic partials over a noise tick). */
function clank() {
  const n = SR * 0.5, out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / SR;
    out[i] = (Math.sin(2 * Math.PI * 523 * t) * 0.6 + Math.sin(2 * Math.PI * 1307 * t) * 0.35 + Math.sin(2 * Math.PI * 2210 * t) * 0.2) * Math.exp(-t * 14)
      + noise() * Math.exp(-t * 90) * 0.5;
  }
  return out;
}

/** A short dry tick: a UI tap. */
function click() {
  const n = SR * 0.05, out = new Float32Array(n); let prev = 0;
  for (let i = 0; i < n; i++) { const t = i / SR, x = noise(); out[i] = ((x - prev) * 0.6 + Math.sin(2 * Math.PI * 3200 * t)) * Math.exp(-t * 160); prev = x; }
  return out;
}
/** A low thump with a little grit: a weight set down, an impact under a big number. */
function impact() {
  const n = SR * 0.6, out = new Float32Array(n); let ph = 0, lp = 0;
  for (let i = 0; i < n; i++) { const t = i / SR; ph += 2 * Math.PI * (38 + 70 * Math.exp(-t * 20)) / SR; lp += 0.08 * (noise() - lp); out[i] = Math.sin(ph) * Math.exp(-t * 6) + lp * Math.exp(-t * 30) * 1.5; }
  return out;
}
/** Two soft rising notes: a message arriving. Nobody's ringtone; a plain fifth on sines. */
function notify() {
  const n = SR * 0.5, out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / SR, note = (f, at) => (t >= at ? Math.sin(2 * Math.PI * f * (t - at)) * Math.exp(-(t - at) * 9) * Math.min(1, (t - at) * 300) : 0);
    out[i] = note(880, 0) + note(1318.5, 0.11);
  }
  return out;
}

mkdirSync(OUT, { recursive: true });
wav('drive', bed({ bpm: 124, seconds: 40, drums: true, clapOn: true, bassWave: 'saw', padVol: 0.12, hatVol: 0.22 }), 2.5);
wav('pulse', bed({ bpm: 104, seconds: 40, drums: true, clapOn: false, bassWave: 'square', padVol: 0.16, hatVol: 0.16 }), 2.5);
wav('glow', bed({ bpm: 88, seconds: 45, drums: false, clapOn: false, bassWave: 'sine', padVol: 0.3, hatVol: 0 }), 2);
wav('pop', pop());
wav('whoosh', whoosh());
wav('ding', ding());
wav('clank', clank());
wav('click', click());
wav('impact', impact());
wav('notify', notify());
