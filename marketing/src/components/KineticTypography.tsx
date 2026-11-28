import React from 'react';
import { useCurrentFrame } from 'remotion';
import { FONTS, type Style } from '../theme';
import { enter } from './motion';

// Words land one after another (2 frames apart), so the line reads at speech pace even muted.
// The emphasised word takes the style's accent colour; nothing else is coloured.
export const KineticTypography: React.FC<{
  text: string; emphasis?: string; style: Style; size?: number; delay?: number; align?: 'left' | 'center';
}> = ({ text, emphasis, style, size = 112, delay = 0, align = 'left' }) => {
  const f = useCurrentFrame();
  const words = text.split(' ');
  const hot = new Set((emphasis ?? '').toLowerCase().split(' ').filter(Boolean));
  return (
    <div style={{ fontFamily: FONTS.heading, fontWeight: 700, fontSize: size, lineHeight: 1.06, color: style.ink, textAlign: align, letterSpacing: -1.5 }}>
      {words.map((w, i) => {
        const t = enter(f, delay + i * 2, 16);
        const isHot = hot.has(w.toLowerCase().replace(/[^\p{L}\p{N}%.,]/gu, '').replace(/[.,]$/, ''));
        return (
          <span key={i} style={{
            display: 'inline-block', marginRight: size * 0.24, opacity: t,
            transform: `translateY(${(1 - t) * size * 0.5}px)`, color: isHot ? style.accent : undefined,
          }}>{w}</span>
        );
      })}
    </div>
  );
};
