import React from 'react';
import { useCurrentFrame } from 'remotion';
import { FONTS, HEIGHT, SAFE, type Style } from '../theme';
import { enter } from './motion';

// The muted viewer's story (retention-framework.md S1): a high-contrast chip above
// the platform's bottom overlay, never under it. Words pop in at reading pace.
export const Captions: React.FC<{ text: string; style: Style }> = ({ text, style }) => {
  const f = useCurrentFrame();
  const words = text.split(' ');
  const t = enter(f, 4);
  const darkChip = style.bg !== '#F3EFE8';
  return (
    <div style={{ position: 'absolute', left: SAFE.left, right: SAFE.right, top: HEIGHT - SAFE.bottom - 40, display: 'flex', justifyContent: 'center' }}>
      <div style={{
        transform: `translateY(-100%) scale(${0.9 + 0.1 * t})`, opacity: t, padding: '20px 30px', borderRadius: 22, maxWidth: 840,
        background: darkChip ? 'rgba(10,10,10,0.82)' : 'rgba(255,255,255,0.94)', color: darkChip ? '#FFFFFF' : '#1C1C1C',
        fontFamily: FONTS.body, fontWeight: 600, fontSize: 46, lineHeight: 1.2, textAlign: 'center', boxShadow: '0 12px 40px rgba(0,0,0,0.25)',
      }}>
        {words.map((w, i) => (
          <span key={i} style={{ opacity: f >= 4 + i * 3 ? 1 : 0.15 }}>{w}{i < words.length - 1 ? ' ' : ''}</span>
        ))}
      </div>
    </div>
  );
};

/** A small tag above a device: what the viewer is looking at ("Trainer Console", "Client's app"). */
export const FeatureHighlight: React.FC<{ text: string; style: Style; top?: number }> = ({ text, style, top = SAFE.top + 40 }) => {
  const f = useCurrentFrame();
  const t = enter(f, 6);
  return (
    <div style={{ position: 'absolute', top, left: 0, right: 0, display: 'flex', justifyContent: 'center' }}>
      <div style={{
        opacity: t, transform: `translateY(${(1 - t) * -30}px)`, padding: '14px 28px', borderRadius: 999,
        // Solid, so the tag reads over any screenshot a camera push slides under it.
        border: '3px solid #FF6B3E', color: '#FFFFFF', background: 'rgba(12,12,12,0.9)',
        fontFamily: FONTS.body, fontWeight: 700, fontSize: 38, letterSpacing: 1, textTransform: 'uppercase',
      }}>{text}</div>
    </div>
  );
};
