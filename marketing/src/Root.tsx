import React from 'react';
import { Composition } from 'remotion';
import { beatsOf } from './info/timeline';
import { InfoReelView } from './info/InfoReelView';
import { REELS_DE } from './info/reels.de';
import { FPS, HEIGHT, WIDTH } from './theme';
import { timeline } from './timing';
import { VIDEOS } from './videos';
import { Video } from './Video';

// One composition per video and language (de-<id>, en-<id>), and one per extra hook variant
// (de-<id>--h2, de-<id>--h3) for A/B tests. German is the info-reel format (src/info/);
// the English set is the earlier screen-recording format (src/Video.tsx).
const id = (lang: string, video: string, hook: number) => `${lang}-${video}${hook ? `--h${hook + 1}` : ''}`;

export const Root: React.FC = () => (
  <>
    {REELS_DE.flatMap((reel) => reel.hooks.map((_, hook) => (
      <Composition key={id('de', reel.id, hook)} id={id('de', reel.id, hook)} component={InfoReelView}
        durationInFrames={beatsOf(reel, hook).total} fps={FPS} width={WIDTH} height={HEIGHT} defaultProps={{ video: reel, hook }} />
    )))}
    {VIDEOS.flatMap((video) => video.hooks.map((_, hook) => (
      <Composition key={id(video.lang, video.id, hook)} id={id(video.lang, video.id, hook)} component={Video}
        durationInFrames={timeline(video).total} fps={FPS} width={WIDTH} height={HEIGHT} defaultProps={{ video, hook }} />
    )))}
  </>
);
