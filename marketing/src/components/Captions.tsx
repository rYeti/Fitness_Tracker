import React from 'react';
import { HEIGHT, SAFE } from '../theme';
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
