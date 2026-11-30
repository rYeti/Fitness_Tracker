import React from 'react';
import { useCurrentFrame, useVideoConfig } from 'remotion';
import { useNumber } from '../lang';
import { FONTS } from '../theme';
import { NativeText, outline } from './NativeText';
import { ease, progress } from './motion';

// One big number, counting up over the first ~45% of the beat and then held, with its
// meaning in a text box and its source in small outlined text underneath.
export const AnimatedCounter: React.FC<{
  value: number; decimals?: number; prefix?: string; suffix?: string; label: string; source?: string;
}> = ({ value, decimals = 0, prefix = '', suffix = '', label, source }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const fmt = useNumber();
  const t = ease(progress(f, 2, durationInFrames * 0.45));
  return (
    <div style={{ textAlign: 'center', width: '100%' }}>
      <div style={{
        fontFamily: FONTS.heading, fontWeight: 700, fontSize: 230, lineHeight: 1, color: '#FFFFFF', letterSpacing: -4,
        textShadow: outline(12),
      }}>{prefix}{fmt(value * t, decimals)}<span style={{ fontSize: 110 }}>{suffix}</span></div>
      <div style={{ marginTop: 40, padding: '0 40px' }}><NativeText text={label} size={56} delay={6} /></div>
      {source && <div style={{ marginTop: 34, padding: '0 60px' }}><NativeText text={source} variant="stroke" size={34} delay={12} /></div>}
    </div>
  );
};
