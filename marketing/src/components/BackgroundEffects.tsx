import React from 'react';
import { AbsoluteFill, useCurrentFrame } from 'remotion';
import type { Style, StyleName } from '../theme';

// One moving backdrop per style, so no frame is ever a dead flat colour (retention-framework.md B1).
export const BackgroundEffects: React.FC<{ name: StyleName; style: Style }> = ({ name, style }) => {
  const f = useCurrentFrame();
  const drift = Math.sin(f / 70);
  const base: React.CSSProperties = { backgroundColor: style.bg };

  if (name === 'ember' || name === 'slate') {
    const a = name === 'ember' ? 0.38 : 0.16;
    return (
      <AbsoluteFill style={base}>
        <AbsoluteFill style={{ background: `radial-gradient(circle at ${30 + drift * 12}% ${18 + Math.cos(f / 90) * 6}%, rgba(255,107,62,${a}) 0%, transparent 45%)` }} />
        <AbsoluteFill style={{ background: `radial-gradient(circle at ${75 - drift * 10}% ${85 + drift * 4}%, rgba(255,107,62,${a * 0.7}) 0%, transparent 40%)` }} />
        {name === 'slate' && (
          <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(255,255,255,0.06) 2px, transparent 2px)', backgroundSize: '44px 44px', backgroundPosition: `${f * 0.4}px ${f * 0.2}px` }} />
        )}
        <AbsoluteFill style={{ background: 'linear-gradient(180deg, rgba(0,0,0,0.35) 0%, transparent 25%, transparent 70%, rgba(0,0,0,0.55) 100%)' }} />
      </AbsoluteFill>
    );
  }
  if (name === 'noir') {
    const x = ((f * 9) % 2600) - 800;
    return (
      <AbsoluteFill style={base}>
        <AbsoluteFill style={{ background: `linear-gradient(115deg, transparent ${x / 30}%, rgba(255,107,62,0.10) ${x / 30 + 8}%, transparent ${x / 30 + 16}%)` }} />
        <AbsoluteFill style={{ background: 'radial-gradient(circle at 50% 40%, rgba(255,255,255,0.06), transparent 60%)' }} />
      </AbsoluteFill>
    );
  }
  if (name === 'paper') {
    return (
      <AbsoluteFill style={base}>
        <div style={{ position: 'absolute', width: 900, height: 900, borderRadius: 450, right: -380 + drift * 30, top: -300, background: 'rgba(255,107,62,0.16)' }} />
        <div style={{ position: 'absolute', width: 600, height: 600, borderRadius: 300, left: -260, bottom: -160 - drift * 20, background: 'rgba(51,51,51,0.06)' }} />
      </AbsoluteFill>
    );
  }
  if (name === 'blueprint') {
    return (
      <AbsoluteFill style={base}>
        <AbsoluteFill style={{
          backgroundImage: 'linear-gradient(rgba(143,166,196,0.13) 2px, transparent 2px), linear-gradient(90deg, rgba(143,166,196,0.13) 2px, transparent 2px)',
          backgroundSize: '120px 120px', backgroundPosition: `0 ${f * 0.8}px`,
        }} />
        <AbsoluteFill style={{ background: 'radial-gradient(circle at 50% 35%, rgba(255,177,153,0.14), transparent 55%)' }} />
      </AbsoluteFill>
    );
  }
  // signal: orange field with slow concentric rings
  return (
    <AbsoluteFill style={base}>
      {[0, 1, 2, 3].map((i) => {
        const r = 300 + (((f * 3) + i * 260) % 1040);
        return <div key={i} style={{ position: 'absolute', left: 540 - r, top: 900 - r, width: r * 2, height: r * 2, borderRadius: r, border: '3px solid rgba(255,255,255,0.12)' }} />;
      })}
    </AbsoluteFill>
  );
};
