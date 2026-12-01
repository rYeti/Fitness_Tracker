import manifest from './voice-manifest.json';
import { type AudioConfig, langOf, TTS_FORMAT, TTS_MODEL, VOICES } from './config';

/**
 * A narration line is written for the ear and shown as subtitles. Two texts come out of it:
 * what the viewer reads (the written words, `*word*` marks emphasis) and what the voice is sent
 * (each word through the pronunciation aliases). Both split on whitespace into the same number
 * of tokens, so the n-th spoken word's timing is the n-th written word's timing: an alias is
 * one token ("Fordsch-Form", never "Fordsch Form").
 */
export const ALIASES: Record<'de' | 'en', Record<string, string>> = {
  de: {
    ForgeForm: 'Fordsch-Form', // the English "forge", not the German "Forge"
    RPE: 'R.P.E.', // "Er-Pe-E" was heard with the E twice (1 Dec 2026); the owner is choosing between R.P.E., RPE and R-P-E
    Skyr: 'Skühr',
    kcal: 'Kilokalorien',
    kg: 'Kilo',
    g: 'Gramm',
    'Wdh.': 'Wiederholungen',
    '×': 'mal',
    '≈': 'rund',
    '%': 'Prozent',
  },
  en: { RPE: 'R-P-E', kcal: 'calories', kg: 'kilos', g: 'grams', '×': 'times', '≈': 'about', '%': 'percent' },
};

const EDGE = /^([„“"'(\[]*)(.*?)([,.:;!?…“"')\]]*)$/u;

export type Token = { text: string; spoken: string; emphasis: boolean };

/** The words of a script line: shown text, spoken text, and whether it is stressed. */
export function tokensOf(line: string, lang: 'de' | 'en'): Token[] {
  return line.split(/\s+/).filter(Boolean).map((raw) => {
    const emphasis = raw.includes('*');
    const text = raw.replace(/\*/g, '');
    const alias = ALIASES[lang][text];
    if (alias) return { text, spoken: alias, emphasis };
    const [, lead, core, trail] = text.match(EDGE)!;
    const a = ALIASES[lang][core];
    return { text, spoken: a ? `${lead}${a}${trail}` : text, emphasis };
  });
}

export const spokenOf = (tokens: Token[]) => tokens.map((t) => t.spoken).join(' ');

/** FNV-1a, 64 bit: synchronous, so the composition and the scripts compute the same key. */
export function fnv1a64(s: string) {
  let h = 0xcbf29ce484222325n;
  for (const byte of new TextEncoder().encode(s)) h = BigInt.asUintN(64, (h ^ BigInt(byte)) * 0x100000001b3n);
  return h.toString(16).padStart(16, '0');
}

/** What decides the audio, in a fixed order: change any of it and the line is a new file. */
/** The voice_settings a model is sent, and so the ones in the cache key: v3 gets stability alone (what the owner heard). */
export function settingsOf(model: string, s: (typeof VOICES)[keyof typeof VOICES]['settings']): Record<string, number | boolean> {
  return model === 'eleven_v3' ? { stability: s.stability }
    : { stability: s.stability, similarity_boost: s.similarity_boost, style: s.style, use_speaker_boost: s.use_speaker_boost, speed: s.speed };
}
export function requestOf(spoken: string, voiceId: string, settings: (typeof VOICES)[keyof typeof VOICES]['settings']) {
  return { text: spoken, voiceId, modelId: TTS_MODEL, settings: settingsOf(TTS_MODEL, settings), format: TTS_FORMAT };
}
export const cacheKey = (r: ReturnType<typeof requestOf>) => fnv1a64(JSON.stringify([r.text, r.voiceId, r.modelId, r.settings, r.format]));

export type Alignment = { characters: string[]; character_start_times_seconds: number[]; character_end_times_seconds: number[] };
export type TimedWord = [text: string, start: number, end: number];

/** ElevenLabs' character alignment, folded into words (runs of non-whitespace characters). */
export function wordsFromAlignment(a: Alignment): TimedWord[] {
  const words: TimedWord[] = [];
  let cur: TimedWord | null = null;
  a.characters.forEach((ch, i) => {
    if (/\s/.test(ch)) { cur = null; return; }
    if (!cur) { cur = [ch, a.character_start_times_seconds[i], a.character_end_times_seconds[i]]; words.push(cur); return; }
    cur[0] += ch;
    cur[2] = a.character_end_times_seconds[i];
  });
  return words;
}

/** Why a line's timing can't be trusted, or null: the words must be the spoken words, in order, inside the file. */
export function alignmentProblem(words: TimedWord[], tokens: Token[], seconds: number): string | null {
  if (words.length !== tokens.length) return `alignment has ${words.length} words, the line has ${tokens.length}`;
  for (const [i, [text, start, end]] of words.entries()) {
    if (text !== tokens[i].spoken) return `word ${i + 1} is "${text}" in the alignment, "${tokens[i].spoken}" in the line`;
    if (end < start || start < (words[i - 1]?.[1] ?? 0)) return `word ${i + 1} ("${text}") runs backwards`;
    if (end > seconds + 0.25) return `word ${i + 1} ends at ${end.toFixed(2)} s, after the file (${seconds.toFixed(2)} s)`;
  }
  return null;
}

type Entry = { seconds: number; words: TimedWord[] };
const voiced = manifest as unknown as Record<string, Entry>; // JSON infers (string | number)[][] for the word tuples

export type VoiceLine = {
  tokens: Token[];
  key: string;
  seconds: number;
  /** [start, end] seconds per token, from the alignment, or spread over an estimated length. */
  times: [number, number][];
  /** No file (or no usable alignment): Studio may preview it marked as estimated; a render refuses. */
  estimated: boolean;
  problem: string | null;
};

/** One narration line under a config: its file and timing when generated, an estimate when not. */
export function voiceLine(line: string, config: AudioConfig): VoiceLine {
  const lang = langOf(config);
  const tokens = tokensOf(line, lang);
  const voice = VOICES[config.voiceProfile];
  const key = cacheKey(requestOf(spokenOf(tokens), voice.voiceId[lang], voice.settings));
  const entry = voiced[key];
  const problem = !voice.voiceId[lang] ? `no ${lang} voice chosen for "${config.voiceProfile}" (src/audio/config.ts)`
    : !entry ? `no audio for "${line}": run node scripts/make-voice.mjs`
    : ((p) => p && `"${line}" (${key}): ${p}`)(alignmentProblem(entry.words, tokens, entry.seconds));
  if (entry && !problem) return { tokens, key, seconds: entry.seconds, times: entry.words.map((w) => [w[1], w[2]]), estimated: false, problem };
  // estimate: ~2.6 words a second at speed 1, each word's share by its length
  const seconds = tokens.length / (2.6 * voice.settings.speed) + 0.3;
  const total = tokens.reduce((n, t) => n + t.spoken.length + 1, 0);
  let at = 0.1;
  const times = tokens.map((t) => { const d = ((t.spoken.length + 1) / total) * (seconds - 0.2); const span: [number, number] = [at, at + d * 0.9]; at += d; return span; });
  return { tokens, key, seconds, times, estimated: true, problem };
}
