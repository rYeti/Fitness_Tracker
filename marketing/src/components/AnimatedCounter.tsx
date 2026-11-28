import React from 'react';
import { useCurrentFrame, useVideoConfig } from 'remotion';
import { useNumber } from '../lang';
import { FONTS, type Style } from '../theme';
import { ease, enter, progress } from './motion';

// Counts up to the value over the first ~45% of the scene, then holds it so it can be read.
export const AnimatedCounter: React.FC<{
  value: number; decimals?: number; prefix?: string; suffix?: string; label: string; source?: string; style: Style;
}> = ({ value, decimals = 0, prefix = '', suffix = '', label, source, style }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const fmt = useNumber();
  const t = ease(progress(f, 4, durationInFrames * 0.45));
  const shown = fmt(value * t, decimals);
  const land = enter(f, Math.round(durationInFrames * 0.45), 10);
  return (
    <div style={{ textAlign: 'center', width: '100%' }}>
      <div style={{
        fontFamily: FONTS.heading, fontWeight: 700, fontSize: 250, color: style.accent, letterSpacing: -6, lineHeight: 1,
        transform: `scale(${1 + 0.06 * Math.sin(land * Math.PI)})`,
      }}>{prefix}{shown}<span style={{ fontSize: 120, letterSpacing: -2 }}>{suffix}</span></div>
      <div style={{ fontFamily: FONTS.heading, fontWeight: 600, fontSize: 62, color: style.ink, marginTop: 30, padding: '0 40px', lineHeight: 1.15 }}>{label}</div>
      {source && <div style={{ fontFamily: FONTS.body, fontWeight: 500, fontSize: 32, color: style.muted, marginTop: 34, opacity: enter(f, 20) }}>{source}</div>}
    </div>
  );
};

/** A bar that fills to `value` of `max`, coloured by its status tone. */
export const ProgressAnimation: React.FC<{ value: number; max: number; color: string; label: string; style: Style; delay?: number }> = ({ value, max, color, label, style, delay = 0 }) => {
  const f = useCurrentFrame();
  const fmt = useNumber();
  const t = ease(progress(f, delay, delay + 30));
  const pct = Math.min(1, value / max);
  return (
    <div style={{ width: '100%', marginBottom: 46 }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', fontFamily: FONTS.body, fontWeight: 700, fontSize: 44, color: style.ink, marginBottom: 14 }}>
        <span>{label}</span><span style={{ fontFamily: FONTS.heading }}>{fmt(value * t)} g</span>
      </div>
      <div style={{ height: 30, borderRadius: 999, background: 'rgba(255,255,255,0.12)', overflow: 'hidden' }}>
        <div style={{ width: `${pct * t * 100}%`, height: '100%', borderRadius: 999, background: color }} />
      </div>
    </div>
  );
};
