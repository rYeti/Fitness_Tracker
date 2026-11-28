// The app's own fonts (CLAUDE.md "Design tokens"); the app on screen carries the rest of the brand.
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

// One look for every video, the way a creator's account has one: screen recordings with
// platform-style text boxes over them, hard cuts. A brand look (glows, mockups, logo cards)
// read as an ad, not as a post (docs/marketing/video-engine.md §8).
export const NATIVE = {
  box: '#FFFFFF', // the text box TikTok and Reels users put over a clip
  boxInk: '#111111',
  stroke: '#000000', // outline for white text straight over footage
  highlight: '#FF3B30', // the circle an editor draws around the thing to look at
} as const;
