import React from 'react';
import { AbsoluteFill, useCurrentFrame } from 'remotion';
import { FPS } from '../theme';
import { enter } from './motion';

export type Enter = 'rise' | 'whip' | 'slide' | 'zoom';

// How a scene arrives, in ~200 ms (CLAUDE.md "Interaction & motion": 150–250 ms, ease-out).
// Each style has one, so a video's cuts feel like one hand made them.
export const SceneTransition: React.FC<{ kind: Enter; children: React.ReactNode; first?: boolean }> = ({ kind, children, first }) => {
  const f = useCurrentFrame();
  if (first) return <AbsoluteFill>{children}</AbsoluteFill>; // frame 0 is already the hook (rule O1)
  const t = enter(f, 0, 22);
  const blur = Math.max(0, (1 - t) * (kind === 'whip' ? 18 : 6));
  const transform = {
    rise: `translateY(${(1 - t) * 140}px)`,
    whip: `translateX(${(1 - t) * 520}px) skewX(${(1 - t) * -8}deg)`,
    slide: `translateX(${(1 - t) * -260}px)`,
    zoom: `scale(${1.18 - 0.18 * t})`,
  }[kind];
  return <AbsoluteFill style={{ transform, opacity: Math.min(1, f / (FPS * 0.12)), filter: blur > 0.3 ? `blur(${blur}px)` : undefined }}>{children}</AbsoluteFill>;
};
