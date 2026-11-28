import { interpolate, spring } from 'remotion';
import { FPS } from '../theme';

/** 0→1 spring that starts at `delay` frames; the house motion (ease-out, no wobble past ~250 ms). */
export const enter = (frame: number, delay = 0, damping = 18) =>
  spring({ frame: frame - delay, fps: FPS, config: { damping, stiffness: 140, mass: 0.7 } });

/** Linear 0→1 over [from, to] frames, clamped. */
export const progress = (frame: number, from: number, to: number) =>
  interpolate(frame, [from, to], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });

/** Ease-in-out cubic, for camera moves that should feel steered rather than sprung. */
export const ease = (t: number) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);
