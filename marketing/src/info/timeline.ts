import { type AudioConfig, langOf, resolveAudio } from '../audio/config';
import { voiceLine, type VoiceLine } from '../audio/speech';
import { FPS } from '../theme';
import { NARRATION_DE } from './narration.de';
import type { InfoReel, Narration, Step } from './types';

/** Voice-over scripts by language. There is no English script for any reel yet: a reel switched
 *  to English says so (a problem in Studio, a refusal to render) instead of being machine-translated. */
export const SCRIPTS: Record<'de' | 'en', Record<string, Narration>> = { de: NARRATION_DE, en: {} };

const GAP = 0.3; // breath between lines
export const VOICE_LEAD = 4; // frames between a beat's cut and its first word

/** One beat per on-screen line, in order: intro (hook, turn), every chapter step, outro. `voice` when narrated. */
export type Beat = (
  | { part: 'intro'; step: 0 | 1 }
  | { part: 'chapter'; chapter: number; step: number }
  | { part: 'outro' }
) & { at: number; frames: number; vo: string; voice?: VoiceLine };

type Untimed = Beat extends infer B ? (B extends Beat ? Omit<B, 'at' | 'frames' | 'voice'> : never) : never; // Omit, per member of the union

/** Seconds a line stays up in a silent reel: read at a quick pace, never under a second and a half. */
const readSeconds = (text: string) => Math.max(1.5, stripMarks(text).split(/\s+/).length / 3.2 + 0.8);
/** A narrated reel's line with no recording: a speaking pace. */
const speakSeconds = (text: string) => Math.max(1.6, text.split(/\s+/).length / 2.6 + 0.5);

/**
 * The reel's beats under an audio config. Without a voice-over a beat lasts as long as its line
 * takes to read; with one, at least as long as its spoken line (and the narration's timing comes
 * from the alignment when the audio exists, an estimate when it doesn't, which `problems` names).
 */
export function beatsOf(reel: InfoReel, hook = 0, audio: AudioConfig = resolveAudio(reel.audio)) {
  const promise = stripMarks(reel.hooks[hook] ?? reel.hooks[0]);
  // a silent reel opens on its hook (the problem) and turns on intro.vo; a narrated one the other way round
  const lines: Untimed[] = [
    { vo: reel.silent ? promise : reel.intro.vo, part: 'intro', step: 0 },
    { vo: reel.silent ? reel.intro.vo : promise, part: 'intro', step: 1 },
    ...reel.chapters.flatMap((c, chapter) => c.steps.map((s: Step, step) => ({ vo: s.vo, part: 'chapter' as const, chapter, step }))),
    { vo: reel.outro.vo, part: 'outro' },
  ];
  const problems: string[] = [];
  let spoken: string[] = [];
  if (audio.voiceoverEnabled) {
    const script = SCRIPTS[langOf(audio)][reel.id];
    if (!script) problems.push(`no ${langOf(audio) === 'en' ? 'English' : 'German'} voice-over script for "${reel.id}" yet`);
    else if (script.lines.length !== lines.length - 1) problems.push(`the script has ${script.lines.length} lines after the hook, the reel has ${lines.length - 1} beats`);
    else spoken = [script.hooks[hook] ?? script.hooks[0], ...script.lines];
  }
  let at = 0;
  const beats = lines.map((b, i) => {
    const voice = spoken[i] ? voiceLine(spoken[i], audio) : undefined;
    if (voice?.problem) problems.push(voice.problem);
    const base = reel.silent ? readSeconds(b.vo) + (b.part === 'intro' && b.step === 0 ? 1.2 : 0) : speakSeconds(b.vo);
    const seconds = voice ? Math.max(reel.silent ? base : 0, voice.seconds + VOICE_LEAD / FPS + GAP) : base;
    const beat = { ...b, at, frames: Math.round(seconds * FPS), voice } as Beat;
    at += beat.frames;
    return beat;
  });
  return { beats, total: at + Math.round(0.6 * FPS), problems }; // a short hold after the last line
}

/** "{y:20 g} Protein" -> "20 g Protein": the line without its colour marks. */
export const stripMarks = (s: string) => s.replace(/\{[ygrb]:([^}]*)\}/g, '$1');
