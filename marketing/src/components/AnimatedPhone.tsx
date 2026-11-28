import React from 'react';
import { Img, interpolate, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { COLORS, HEIGHT, WIDTH } from '../theme';
import type { Rect, Shot } from '../types';
import { ease, enter, progress } from './motion';

export const shotSrc = (shot: Shot) => staticFile(`marketing/screenshots/${shot}`);

/**
 * Moves a device toward one region of its screen over the scene: the camera
 * directs attention (retention-framework.md B2). `box` is the device's screen
 * size on the stage; the stage centre is where the focus region ends up.
 */
function useCamera(box: { w: number; h: number; top: number }, focus: Rect | undefined, maxScale: number, minScale = 1) {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  if (!focus) return { transform: `scale(${interpolate(f, [0, durationInFrames], [1, 1.04])})` };
  const t = ease(progress(f, 8, Math.max(20, durationInFrames * 0.55)));
  const target = Math.max(minScale, Math.min(maxScale, (WIDTH * 0.86) / (focus.w * box.w), (HEIGHT * 0.5) / (focus.h * box.h)));
  const s = 1 + (target - 1) * t;
  // Focus centre in stage pixels, before scaling about the stage centre.
  const fx = WIDTH / 2 - box.w / 2 + (focus.x + focus.w / 2) * box.w;
  const fy = box.top + (focus.y + focus.h / 2) * box.h;
  const cy = HEIGHT * 0.44;
  const dx = (WIDTH / 2 - fx) * t;
  const dy = (cy - fy) * t;
  return { transform: `translate(${dx}px, ${dy}px) scale(${s})`, transformOrigin: `${fx}px ${fy}px` };
}

const Highlight: React.FC<{ rect: Rect; delay: number }> = ({ rect, delay }) => {
  const f = useCurrentFrame();
  const t = enter(f, delay);
  const pulse = 0.5 + 0.5 * Math.sin((f - delay) / 6);
  return (
    <div style={{
      position: 'absolute', left: `${rect.x * 100}%`, top: `${rect.y * 100}%`, width: `${rect.w * 100}%`, height: `${rect.h * 100}%`,
      border: `${5}px solid ${COLORS.orange}`, borderRadius: 18, opacity: t,
      boxShadow: `0 0 ${20 + pulse * 30}px rgba(255,107,62,${0.35 + pulse * 0.3})`, transform: `scale(${1.08 - 0.08 * t})`,
    }} />
  );
};

export const AnimatedPhone: React.FC<{ shot: Shot; focus?: Rect; highlight?: Rect; tilt?: boolean }> = ({ shot, focus, highlight, tilt }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const w = 700, h = Math.round(w / (1080 / 2280)), top = 150;
  const cam = useCamera({ w, h, top }, focus, 2.4);
  const inT = enter(f, 0, 20);
  const rot = tilt ? interpolate(f, [0, durationInFrames], [-14, 6]) : 0;
  return (
    <div style={{ position: 'absolute', inset: 0, ...cam }}>
      <div style={{
        position: 'absolute', left: WIDTH / 2 - w / 2 - 16, top: top - 16, width: w + 32, height: h + 32, borderRadius: 86,
        background: '#0B0B0B', boxShadow: '0 40px 120px rgba(0,0,0,0.55), inset 0 0 0 3px #2A2A2A',
        transform: `perspective(2400px) rotateY(${rot}deg) translateY(${(1 - inT) * 220}px)`, opacity: inT,
      }}>
        <div style={{ position: 'absolute', left: 16, top: 16, width: w, height: h, borderRadius: 72, overflow: 'hidden', background: '#000' }}>
          <Img src={shotSrc(shot)} style={{ width: '100%', height: '100%', objectFit: 'cover', objectPosition: 'top' }} />
          {highlight && <Highlight rect={highlight} delay={Math.round(durationInFrames * 0.35)} />}
        </div>
      </div>
    </div>
  );
};

export const BrowserFrame: React.FC<{ shot: Shot; focus?: Rect; highlight?: Rect }> = ({ shot, focus, highlight }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const w = 1000, h = Math.round(w / 1.6), bar = 46, top = 560;
  // A whole console page is unreadable at phone width, so the camera always closes in.
  const cam = useCamera({ w, h, top: top + bar }, focus, 3.2, 1.5);
  const inT = enter(f, 0, 20);
  return (
    <div style={{ position: 'absolute', inset: 0, ...cam }}>
      <div style={{
        position: 'absolute', left: WIDTH / 2 - w / 2, top, width: w, height: h + bar, borderRadius: 22, overflow: 'hidden',
        background: '#1A1A1A', boxShadow: '0 40px 120px rgba(0,0,0,0.5)', opacity: inT, transform: `translateY(${(1 - inT) * 160}px)`,
      }}>
        <div style={{ height: bar, display: 'flex', alignItems: 'center', gap: 12, paddingLeft: 22, background: '#262626' }}>
          {['#FF5F57', '#FEBC2E', '#28C840'].map((c) => <div key={c} style={{ width: 16, height: 16, borderRadius: 8, background: c }} />)}
          <div style={{ marginLeft: 24, height: 26, width: 420, borderRadius: 13, background: '#3A3A3A', color: '#BDBDBD', fontSize: 17, display: 'flex', alignItems: 'center', paddingLeft: 16, fontFamily: 'sans-serif' }}>app.forgeform.de</div>
        </div>
        <div style={{ position: 'relative', width: w, height: h }}>
          <Img src={shotSrc(shot)} style={{ width: '100%', height: '100%', objectFit: 'cover', objectPosition: 'top' }} />
          {highlight && <Highlight rect={highlight} delay={Math.round(durationInFrames * 0.35)} />}
        </div>
      </div>
    </div>
  );
};
