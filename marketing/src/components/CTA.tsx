import React from 'react';
import { AbsoluteFill, Img, staticFile, useCurrentFrame } from 'remotion';
import { FONTS, type Style } from '../theme';
import { enter } from './motion';

// Short and last (retention-framework.md P2/P3): the icon, one line, where to get it.
// The platform's own button/link carries the click; this only says what it leads to.
export const CTA: React.FC<{ line: string; sub?: string; style: Style }> = ({ line, sub, style }) => {
  const f = useCurrentFrame();
  const icon = enter(f, 0, 12);
  const text = enter(f, 6);
  return (
    <AbsoluteFill style={{ alignItems: 'center', justifyContent: 'center', paddingBottom: 220 }}>
      <Img src={staticFile('brand/app_icon.png')} style={{
        width: 230, height: 230, borderRadius: 52, transform: `scale(${0.6 + 0.4 * icon}) rotate(${(1 - icon) * -12}deg)`,
        boxShadow: '0 24px 80px rgba(255,107,62,0.45)',
      }} />
      <div style={{ fontFamily: FONTS.heading, fontWeight: 700, fontSize: 88, color: style.ink, marginTop: 50, opacity: text, letterSpacing: -1 }}>ForgeForm</div>
      <div style={{ fontFamily: FONTS.heading, fontWeight: 600, fontSize: 58, color: style.ink, marginTop: 26, opacity: text, textAlign: 'center', padding: '0 110px', lineHeight: 1.18 }}>{line}</div>
      {sub && <div style={{
        fontFamily: FONTS.body, fontWeight: 700, fontSize: 40, color: style.ink, marginTop: 44, opacity: enter(f, 12),
        border: `3px solid ${style.accent}`, borderRadius: 999, padding: '16px 34px',
      }}>{sub}</div>}
    </AbsoluteFill>
  );
};
