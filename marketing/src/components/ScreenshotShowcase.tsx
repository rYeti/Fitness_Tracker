import React from 'react';
import { Img, interpolate, useCurrentFrame, useVideoConfig } from 'remotion';
import { WIDTH } from '../theme';
import type { Rect, Shot } from '../types';
import { shotSrc } from './AnimatedPhone';
import { enter } from './motion';

// One region of a real screenshot, lifted out as a card big enough to read on a phone.
// The crop is the only edit; the pixels are the app's (retention-framework.md B4).
// The band a card may use: below the label, above the caption chip.
const BAND = { top: 330, bottom: 1400 };

export const ScreenshotShowcase: React.FC<{ shot: Shot; focus: Rect }> = ({ shot, focus }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const aspect = (focus.h * ratioOf(shot)) / focus.w; // card height per unit of card width
  const cardW = Math.min(WIDTH - 120, (BAND.bottom - BAND.top) / aspect);
  const top = BAND.top + ((BAND.bottom - BAND.top) - cardW * aspect) / 2;
  const scale = cardW / focus.w; // px per unit of image width
  const t = enter(f, 0, 16);
  const drift = interpolate(f, [0, durationInFrames], [1, 1.06]);
  return (
    <div style={{
      position: 'absolute', left: (WIDTH - cardW) / 2, top, width: cardW, borderRadius: 34, overflow: 'hidden',
      boxShadow: '0 30px 90px rgba(0,0,0,0.45), 0 0 0 4px rgba(255,107,62,0.55)', opacity: t,
      transform: `translateY(${(1 - t) * 120}px) rotate(${(1 - t) * -3}deg)`,
    }}>
      <ImgCrop shot={shot} focus={focus} unit={scale} zoom={drift} />
    </div>
  );
};

/** Height / width of each capture group's images (screenshots/INVENTORY.md). */
export const ratioOf = (shot: Shot) => (shot.includes('console-desktop') ? 900 / 1440 : shot.includes('console-mobile') ? 2532 / 1170 : 2280 / 1080);

/** Draws `focus` of the image at `unit` px per image-width, cropped to its box. */
export const ImgCrop: React.FC<{ shot: Shot; focus: Rect; unit: number; zoom?: number }> = ({ shot, focus, unit, zoom = 1 }) => {
  const imgW = unit, imgH = unit * ratioOf(shot);
  const boxW = focus.w * imgW, boxH = focus.h * imgH;
  return (
    <div style={{ width: boxW, height: boxH, overflow: 'hidden', position: 'relative', background: '#fff' }}>
      <Img src={shotSrc(shot)} style={{
        position: 'absolute', width: imgW, height: imgH, left: -focus.x * imgW, top: -focus.y * imgH,
        transform: `scale(${zoom})`, transformOrigin: `${(focus.x + focus.w / 2) * imgW}px ${(focus.y + focus.h / 2) * imgH}px`,
      }} />
    </div>
  );
};
