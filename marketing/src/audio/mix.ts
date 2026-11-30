/**
 * The music's gain, frame by frame. Ducking is derived from where the voice plays, never set by
 * hand: a retimed or regenerated line moves its dip with it. Narration always wins.
 */
export const DUCK = { depth: 0.3, attack: 6, release: 12 }; // ×0.3 ≈ -10.5 dB, in over 0.2 s, out over 0.4 s
export const FADE = { in: 8, out: 30 }; // frames: no click at the start, a one-second tail at the end

const clamp01 = (x: number) => Math.max(0, Math.min(1, x));

/** 1 away from speech, `depth` under it, ramped in before each line starts and out after it ends. */
export function duckGain(frame: number, voice: [from: number, to: number][], d = DUCK) {
  let g = 1;
  for (const [from, to] of voice) {
    const down = clamp01((from - frame) / d.attack); // 1 → 0 over the attack before the line
    const up = clamp01((frame - to) / d.release); // 0 → 1 over the release after it
    g = Math.min(g, d.depth + (1 - d.depth) * Math.max(down, up));
  }
  return g;
}

export function musicGain(frame: number, total: number, volume: number, voice: [number, number][] | null) {
  return volume * clamp01(frame / FADE.in) * clamp01((total - frame) / FADE.out) * (voice ? duckGain(frame, voice) : 1);
}
