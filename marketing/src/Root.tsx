import React from 'react';
import { Composition } from 'remotion';
import { FPS, HEIGHT, WIDTH } from './theme';
import { timeline } from './timing';
import { VIDEOS } from './videos';
import { Video } from './Video';

// One composition per video and language (de-<id>, en-<id>), and one per extra hook variant
// (de-<id>--h2, de-<id>--h3) for A/B tests.
export const Root: React.FC = () => (
  <>
    {VIDEOS.flatMap((video) => video.hooks.map((_, hook) => (
      <Composition key={`${video.id}-${hook}`} id={`${video.lang}-${video.id}${hook ? `--h${hook + 1}` : ''}`} component={Video}
        durationInFrames={timeline(video).total} fps={FPS} width={WIDTH} height={HEIGHT} defaultProps={{ video, hook }} />
    )))}
  </>
);
