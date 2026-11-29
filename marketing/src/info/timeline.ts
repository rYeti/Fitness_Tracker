import manifest from './voice-manifest.json';
import { FPS } from '../theme';
import type { InfoReel, Step } from './types';

/**
 * Every narration line has one audio file, named by a hash of its language and text, so a
 * line shared between reels or hook variants is made once, and a re-recorded line (a person
 * reading the script, not the placeholder voice) just replaces the file of the same name.
 * scripts/make-voice.mjs writes the files and their lengths into voice-manifest.json.
 */
export const voiceKey = (lang: string, text: string) => {
  let h = 0x811c9dc5;
  for (const ch of `${lang}|${text}`) { h ^= ch.codePointAt(0)!; h = Math.imul(h, 0x01000193) >>> 0; }
  return h.toString(16).padStart(8, '0');
};

const voiced = manifest as Record<string, number>;
const GAP = 0.3; // breath between lines

/** Seconds a line takes: its recording, or a reading pace when it has none yet. */
export const lineSeconds = (lang: string, text: string) => {
  const s = voiced[voiceKey(lang, text)];
  return s ? s + GAP : Math.max(1.6, text.split(/\s+/).length / 2.6 + 0.5);
};

/** One beat per narration line, in order: intro title, hook, every chapter step, outro. */
export type Beat =
  | { at: number; frames: number; vo: string; part: 'intro'; step: 0 | 1 }
  | { at: number; frames: number; vo: string; part: 'chapter'; chapter: number; step: number }
  | { at: number; frames: number; vo: string; part: 'outro' };

type Untimed = Beat extends infer B ? (B extends Beat ? Omit<B, 'at' | 'frames'> : never) : never; // Omit, per member of the union

/** Seconds a line stays up in a silent reel: read at a quick pace, never under a second and a half. */
const readSeconds = (text: string) => Math.max(1.5, stripMarks(text).split(/\s+/).length / 3.2 + 0.8);

export function beatsOf(reel: InfoReel, hook = 0) {
  const promise = stripMarks(reel.hooks[hook] ?? reel.hooks[0]);
  // a silent reel opens on its hook (the problem) and turns on intro.vo; a narrated one the other way round
  const lines: Untimed[] = [
    { vo: reel.silent ? promise : reel.intro.vo, part: 'intro', step: 0 },
    { vo: reel.silent ? reel.intro.vo : promise, part: 'intro', step: 1 },
    ...reel.chapters.flatMap((c, chapter) => c.steps.map((s: Step, step) => ({ vo: s.vo, part: 'chapter' as const, chapter, step }))),
    { vo: reel.outro.vo, part: 'outro' },
  ];
  let at = 0;
  const beats = lines.map((b) => {
    const frames = Math.round((reel.silent ? readSeconds(b.vo) + (b.part === 'intro' && b.step === 0 ? 1.2 : 0) : lineSeconds(reel.lang, b.vo)) * FPS);
    const beat = { ...b, at, frames } as Beat;
    at += frames;
    return beat;
  });
  return { beats, total: at + Math.round(0.6 * FPS) }; // a short hold after the last line
}

/** "{y:20 g} Protein" -> "20 g Protein": what the narrator reads. */
export const stripMarks = (s: string) => s.replace(/\{[ygrb]:([^}]*)\}/g, '$1');
