import React from 'react';
import { AbsoluteFill, Img, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { HEIGHT, NATIVE, WIDTH } from '../theme';
import type { Rect, Shot } from '../types';
import { ease, enter, progress } from './motion';

export const shotSrc = (shot: Shot) => staticFile(`marketing/screenshots/${shot}`);

/** Height ÷ width of each capture group's images (screenshots/INVENTORY.md). */
export const ratioOf = (shot: Shot) => (shot.includes('console-desktop') ? 900 / 1440 : shot.includes('console-mobile') ? 2532 / 1170 : 2280 / 1080);

/**
 * A capture filling the frame edge to edge, like a screen recording someone posted, with the
 * slow zoom an editor adds toward the thing to look at (`focus`). A desktop capture starts
 * cropped to a vertical slice around the focus, because a whole console page is unreadable
 * at phone width. The image always covers the frame: the camera never shows an edge.
 */
export const ScreenRecording: React.FC<{ shot: Shot; focus?: Rect; highlight?: Rect; dim?: number; still?: boolean }> = ({ shot, focus, highlight, dim = 0, still }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const r = ratioOf(shot);
  const w0 = Math.max(WIDTH, HEIGHT / r); // cover
  const fx = focus ? focus.x + focus.w / 2 : 0.5;
  const fy = focus ? focus.y + focus.h / 2 : 0;
  // Fit the focus to ~92% of the width and ~55% of the height, at most 3.5x the cover size.
  const target = focus ? Math.max(w0, Math.min((WIDTH * 0.92) / focus.w, (HEIGHT * 0.55) / (focus.h * r), w0 * 3.5)) : w0 * 1.06;
  const t = still ? 0 : ease(progress(f, 4, Math.max(20, durationInFrames * 0.6)));
  const w = w0 + (target - w0) * t;
  const h = w * r;
  const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));
  // Centre on the focus, but when the whole region fits, keep all of it in frame.
  let left = WIDTH / 2 - fx * w;
  if (focus && focus.w * w <= WIDTH - 48) left = clamp(left, WIDTH - 24 - (focus.x + focus.w) * w, 24 - focus.x * w);
  left = clamp(left, WIDTH - w, 0);
  const top = focus ? clamp(HEIGHT * 0.45 - fy * h, HEIGHT - h, 0) : 0; // no focus: from the top, where the app bar is
  return (
    <AbsoluteFill style={{ overflow: 'hidden', background: '#000' }}>
      <div style={{ position: 'absolute', left, top, width: w, height: h }}>
        <Img src={shotSrc(shot)} style={{ width: '100%', height: '100%' }} />
        {highlight && <Circle rect={highlight} delay={Math.round(durationInFrames * 0.4)} />}
      </div>
      {dim > 0 && <AbsoluteFill style={{ background: `rgba(0,0,0,${dim})` }} />}
    </AbsoluteFill>
  );
};

/** The rounded outline someone draws around a number in an editing app. */
const Circle: React.FC<{ rect: Rect; delay: number }> = ({ rect, delay }) => {
  const f = useCurrentFrame();
  const t = enter(f, delay, 16);
  return (
    <div style={{
      position: 'absolute', left: `${rect.x * 100}%`, top: `${rect.y * 100}%`, width: `${rect.w * 100}%`, height: `${rect.h * 100}%`,
      border: `8px solid ${NATIVE.highlight}`, borderRadius: 28, opacity: t, transform: `scale(${1.15 - 0.15 * t}) rotate(-0.6deg)`,
    }} />
  );
};

/** Text-only beats sit on the video's own screen, blurred and darkened, never on a designed background. */
export const Backdrop: React.FC<{ shot?: Shot }> = ({ shot }) => (
  <AbsoluteFill style={{ background: '#0c0c0c', overflow: 'hidden' }}>
    {shot && <Img src={shotSrc(shot)} style={{ position: 'absolute', inset: -60, width: WIDTH + 120, height: HEIGHT + 120, objectFit: 'cover', filter: 'blur(28px) brightness(0.38)' }} />}
  </AbsoluteFill>
);
