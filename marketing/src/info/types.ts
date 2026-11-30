import type { AudioConfig } from '../audio/config';
import type { Audience, Category, Lang, Rect, Shot } from '../types';

/**
 * An info reel: a creator explaining something (docs/marketing/video-engine.md §9). Numbered
 * chapters in which the content builds up as a training log does, row by row: exercises with
 * sets × reps, foods with their protein, numbers, a line, a stamp. Each step lands with its
 * narration line (`vo`). The app appears as one item among them, as the phone screen it is.
 */
export type Item =
  | { kind: 'exercise'; name: string; muscle: string; dose: string }
  /** `bls` is the BLS source code; qa.mjs recomputes kcal and protein from the app's food list. */
  /** `says`: the protein as the app's screen shows it (it rounds its own way), when that screen is on show. */
  | { kind: 'food'; name: string; grams: number; kcal: number; protein: number; bls: string; says?: string }
  | { kind: 'stat'; value: string; label: string }
  | { kind: 'screen'; shot: Shot; focus: Rect; label?: string };

/** A line of text; `{y:…}` yellow, `{g:…}` green, `{r:…}` red, `{b:…}` blue for the words that matter. */
export type Line = string;

export type Step = {
  /** What the narrator says while this step lands. Also the script for a human recording. */
  vo: string;
  item?: Item;
  line?: Line;
  /** Small, muted line: a source. */
  note?: string;
  callout?: string;
  /** The app screen shown behind this step's line; a chapter's steps without one show the nearest step's. */
  screen?: { shot: Shot; focus: Rect };
};

export type Chapter = { heading: string; tag?: string; steps: Step[] };

export type InfoReel = {
  id: string;
  lang: Lang;
  title: string;
  audience: Audience;
  category: Category;
  /** The series line in the header, after the handle ("Protein-Serie"). */
  series: string;
  /** Opening: a big topic word and its tag, said in `vo`; the promise (the hook) lands under it next. */
  intro: { title: string; tag: string; vo: string; items?: Item[] };
  /** Promise lines to test against each other; hooks[0] is the default. Each is also spoken. */
  hooks: string[];
  chapters: Chapter[];
  /** The ending: a question and, when there is one, the word to comment. */
  outro: { ask: string; keyword?: string; sub: string; vo: string };
  /** The upload description: caption, link and hashtags. */
  post: string;
  /**
   * No narrator: the text carries the reel, over a sound chosen at upload (§13). Each line stays up
   * as long as it takes to read, and `vo` is the line shown when a step has no `line` of its own.
   */
  silent?: boolean;
  /** The problem a silent reel opens on: snippets of the coach's mess, piling up under the hook. */
  pain?: string[];
  /** This reel's departures from AUDIO_DEFAULTS (src/audio/config.ts); Studio starts from the result. */
  audio?: Partial<AudioConfig>;
};

/** How a script is written to be spoken (docs/marketing/video-engine.md §16 has one note per style). */
export type NarrationStyle = 'premium-ad' | 'education' | 'trainer-ad' | 'trainee-ad' | 'ugc' | 'cinematic';

/**
 * A reel's voice-over in one language, written for the ear, edited by hand (src/info/narration.de.ts).
 * `*word*` marks a stressed word (it is highlighted in the subtitles); punctuation makes the pauses.
 */
export type Narration = {
  style: NarrationStyle;
  /** Spoken opening per hook variant, same index as the reel's `hooks`. */
  hooks: string[];
  /** One line per following beat, in order: the turn, every chapter step, the outro. '' = no voice on that beat. */
  lines: string[];
};
