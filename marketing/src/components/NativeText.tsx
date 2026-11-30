import React from 'react';
import { useCurrentFrame } from 'remotion';
import { FONTS, NATIVE } from '../theme';
import { enter } from './motion';

/** A solid outline drawn with shadows: -webkit-text-stroke paints over the letters in Chromium. */
export const outline = (r: number) => Array.from({ length: 16 }, (_, i) => {
  const a = (i / 16) * Math.PI * 2;
  return `${(Math.cos(a) * r).toFixed(1)}px ${(Math.sin(a) * r).toFixed(1)}px 0 ${NATIVE.stroke}`;
}).join(', ');

/**
 * Text the way people put it on their own clips: a white box per line (`box`), the dark
 * box the platforms also offer (`dark`, for captions over a busy screen), or white letters
 * with a black outline straight over the footage (`stroke`). It pops in whole,
 * like a text sticker, rather than animating word by word like a title sequence.
 */
export const NativeText: React.FC<{
  text: string; variant?: 'box' | 'dark' | 'stroke'; size?: number; delay?: number; align?: 'center' | 'left';
}> = ({ text, variant = 'box', size = 60, delay = 0, align = 'center' }) => {
  const f = useCurrentFrame();
  const t = enter(f, delay, 14);
  if (f < delay) return null;
  // Fully opaque from its first frame, like a sticker: only the scale pops (frame 0 must show the hook, rule O1).
  const pop = { transform: `scale(${0.86 + 0.14 * t})`, transformOrigin: align === 'center' ? 'center' : 'left center' };
  if (variant === 'stroke') {
    return (
      <div style={{ ...pop, textAlign: align, fontFamily: FONTS.heading, fontWeight: 700, fontSize: size, lineHeight: 1.22, color: '#FFFFFF', textShadow: outline(size / 12) }}>
        {text}
      </div>
    );
  }
  return (
    <div style={{ ...pop, textAlign: align, lineHeight: 1.5 }}>
      <span style={{
        background: variant === 'dark' ? 'rgba(0,0,0,0.8)' : NATIVE.box, color: variant === 'dark' ? '#FFFFFF' : NATIVE.boxInk, fontFamily: FONTS.heading, fontWeight: 700, fontSize: size,
        padding: `${size * 0.12}px ${size * 0.3}px`, borderRadius: size * 0.22,
        WebkitBoxDecorationBreak: 'clone', boxDecorationBreak: 'clone',
      }}>{text}</span>
    </div>
  );
};
