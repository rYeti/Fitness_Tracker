import type { StyleName, Tempo } from './theme';

/** A region of a screenshot as fractions of its width and height (0–1). */
export type Rect = { x: number; y: number; w: number; h: number };

/** Path under public/marketing/screenshots/<lang>/, e.g. 'console-desktop/dashboard.png'. */
export type Shot = string;

type Base = {
  /** Seconds. Omitted: the video's tempo decides. */
  duration?: number;
  /** The line at the bottom of the screen; the muted-viewer's story (retention-framework.md S1). */
  caption?: string;
};

export type Scene = Base &
  (
    | { type: 'hook'; text: string; emphasis?: string; sub?: string; peek?: Shot }
    | { type: 'statement'; lines: string[]; emphasis?: string }
    | { type: 'phone'; shot: Shot; focus?: Rect; highlight?: Rect; tilt?: boolean; label?: string }
    | { type: 'desktop'; shot: Shot; focus?: Rect; highlight?: Rect; label?: string }
    | { type: 'zoom'; shot: Shot; focus: Rect; label?: string }
    | { type: 'counter'; value: number; decimals?: number; prefix?: string; suffix?: string; label: string; source?: string }
    | { type: 'list'; title: string; items: string[] }
    | { type: 'compare'; left: { title: string; lines: string[] }; right: { title: string; shot: Shot; focus?: Rect } }
    | { type: 'chaos'; title: string; messages: string[] }
    | { type: 'split'; left: { label: string; shot: Shot }; right: { label: string; shot: Shot } }
    | { type: 'montage'; shots: { shot: Shot; label: string }[] }
    | { type: 'macros'; protein: number; carbs: number; fat: number; kcal: number; target: number; label: string }
    | { type: 'cta'; line: string; sub?: string }
  );

export type Audience = 'trainers' | 'independent' | 'both';
export type Category = 'education' | 'product' | 'problem' | 'promo';

export type Lang = 'de' | 'en';

export type VideoConfig = {
  id: string;
  /** The language of the copy and of the captured app; German comes first. */
  lang: Lang;
  title: string;
  audience: Audience;
  category: Category;
  /** Storytelling structure, one of video-concepts.md's formats. */
  format: string;
  style: StyleName;
  tempo: Tempo;
  /** Which generated bed in public/audio/ plays under the video. */
  music: 'drive' | 'pulse' | 'glow';
  /** Hook variants for A/B; scenes[0] uses the first. Tracked in analytics by index. */
  hooks: string[];
  scenes: Scene[];
};
