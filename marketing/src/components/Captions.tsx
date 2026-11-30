import React from 'react';
import { getRemotionEnvironment } from 'remotion';
import type { VoiceLine } from '../audio/speech';
import { FONTS, FPS, HEIGHT, SAFE } from '../theme';
import { NativeText } from './NativeText';

// The muted viewer's story (retention-framework.md S1): the platform's dark text box in the
// lower third, readable over any screen, above the platform's bottom overlay.
export const Captions: React.FC<{ text: string }> = ({ text }) => (
  <div style={{ position: 'absolute', left: SAFE.left, right: SAFE.right, bottom: SAFE.bottom + 40, display: 'flex', justifyContent: 'center' }}>
    <NativeText text={text} variant="dark" size={46} delay={3} />
  </div>
);

/** A short line at the top of a screen ("Fix 1", "Beim Kunden:"): a dark text box, so it reads on the light console too. */
export const Label: React.FC<{ text: string }> = ({ text }) => (
  <div style={{ position: 'absolute', top: SAFE.top + 40, left: SAFE.left, right: SAFE.right }}>
    <NativeText text={text} variant="dark" size={48} />
  </div>
);

export const CENTER_Y = HEIGHT * 0.36; // where creators put the main line: upper middle, clear of face and UI

// ── subtitles from the voice's word timings (docs/marketing/video-engine.md §16) ──────────────

const ORANGE = '#FF6B3E';
const STRESS = '#FFB199'; // the reels' {y:} colour, for a stressed word
const ENDS = /[.?!:…]["“”]?$/;

/**
 * The narration line as subtitles, in the reels' caption style (Montserrat on a dark backing) above
 * the platforms' bottom overlay. A page ends at a sentence (and, word by word, after six words);
 * the word being spoken is orange, the ones still to come dimmed; stressed words stay tinted.
 */
export const Subtitles: React.FC<{ voice: VoiceLine; since: number; mode: 'word' | 'sentence' }> = ({ voice, since, mode }) => {
  const t = since / FPS;
  const pages: number[][] = [[]];
  voice.tokens.forEach((tok, i) => {
    const page = pages[pages.length - 1];
    page.push(i);
    if (i < voice.tokens.length - 1 && (ENDS.test(tok.text) || (mode === 'word' && page.length >= 6))) pages.push([]);
  });
  const page = [...pages].reverse().find((p) => voice.times[p[0]][0] <= t) ?? pages[0];
  const current = mode === 'word' ? [...page].reverse().find((i) => voice.times[i][0] <= t) : undefined;
  return (
    <div style={{ position: 'absolute', left: SAFE.left, right: SAFE.right - 30, bottom: SAFE.bottom + 40, textAlign: 'center' }}>
      <span style={{ display: 'inline', fontFamily: FONTS.heading, fontWeight: 700, fontSize: 54, lineHeight: 1.45, color: '#fff', background: 'rgba(18,18,18,0.86)',
        padding: '6px 18px', borderRadius: 14, boxDecorationBreak: 'clone', WebkitBoxDecorationBreak: 'clone' }}>
        {page.map((i) => (
          <span key={i} style={{ color: i === current ? ORANGE : voice.tokens[i].emphasis ? STRESS : '#fff', opacity: mode === 'word' && current !== undefined && i > current ? 0.6 : 1 }}>
            {voice.tokens[i].text}{' '}
          </span>
        ))}
      </span>
      {voice.estimated && <div style={{ marginTop: 10, fontFamily: FONTS.heading, fontWeight: 700, fontSize: 26, color: '#FF8A8A' }}>Timing geschätzt (keine Sprachdatei)</div>}
    </div>
  );
};

/**
 * What stops a video from being rendered as configured (a missing voice, an unlicensed track):
 * listed over the preview in Studio, and a thrown error in a render, so nothing ships on an estimate.
 */
export const AudioProblems: React.FC<{ problems: string[] }> = ({ problems }) => {
  if (!problems.length) return null;
  const unique = [...new Set(problems)];
  if (getRemotionEnvironment().isRendering) throw new Error(`Audio not ready:\n- ${unique.join('\n- ')}`);
  return (
    <div style={{ position: 'absolute', top: 40, left: 40, right: 40, padding: '16px 22px', borderRadius: 12, background: 'rgba(160,20,20,0.92)', color: '#fff',
      fontFamily: FONTS.heading, fontWeight: 700, fontSize: 26, lineHeight: 1.35 }}>
      Vorschau, nicht renderbar:
      {unique.slice(0, 4).map((p) => <div key={p} style={{ fontWeight: 600 }}>· {p}</div>)}
      {unique.length > 4 && <div style={{ fontWeight: 600 }}>· … und {unique.length - 4} weitere</div>}
    </div>
  );
};
