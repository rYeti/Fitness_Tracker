// Design tokens for the videos, taken from the app (CLAUDE.md "Design tokens",
// fittnes_tracker/lib/core/design_tokens.dart) so a video and the app read as one product.
export const COLORS = {
  orange: '#FF6B3E', // Forge Orange: accents, progress, glows. Never under white text.
  orangeFill: '#B24B2B', // ForgeColors.forgeOrangeFill: any fill that carries white text (contrast).
  charcoal: '#333333',
  ink: '#121212',
  surface: '#1E1E1E',
  card: '#2C2C2C',
  light: '#F5F5F5',
  white: '#FFFFFF',
  protein: '#E53935',
  carbs: '#1E88E5',
  fat: '#43A047',
  ok: '#43A047',
  warn: '#F9A825',
  bad: '#E53935',
} as const;

export const FONTS = {
  heading: 'Montserrat, sans-serif', // headings and numbers
  body: '"Exo 2", sans-serif', // labels and captions
} as const;

export const WIDTH = 1080;
export const HEIGHT = 1920;
export const FPS = 30;

// Platform UI covers the top, the bottom (caption, buttons) and the right rail.
// Everything that must be read stays inside this box (retention-framework.md B5).
export const SAFE = { top: 150, bottom: 380, left: 70, right: 120 } as const;

// Beat length per tempo, in seconds (retention-framework.md "Pacing is not always fast").
export const TEMPO = { punchy: 1.6, steady: 2.6, calm: 3.6 } as const;
export type Tempo = keyof typeof TEMPO;

// Each visual style is a full look: background, ink, accent treatment and how scenes enter.
export const STYLES = {
  ember: { bg: COLORS.ink, ink: COLORS.white, muted: '#B5B5B5', accent: COLORS.orange, enter: 'rise' },
  noir: { bg: '#000000', ink: COLORS.white, muted: '#9A9A9A', accent: COLORS.orange, enter: 'whip' },
  paper: { bg: '#F3EFE8', ink: '#1C1C1C', muted: '#5C5C5C', accent: COLORS.orangeFill, enter: 'slide' },
  blueprint: { bg: '#0E1A2B', ink: '#EAF2FF', muted: '#8FA6C4', accent: '#FFB199', enter: 'rise' },
  slate: { bg: '#1B1F24', ink: COLORS.white, muted: '#A7B0BA', accent: COLORS.orange, enter: 'zoom' },
  signal: { bg: COLORS.orangeFill, ink: COLORS.white, muted: '#FFE3D9', accent: COLORS.white, enter: 'whip' },
} as const;
export type StyleName = keyof typeof STYLES;
export type Style = (typeof STYLES)[StyleName];
