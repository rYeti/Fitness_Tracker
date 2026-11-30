import React from 'react';
import { Composition } from 'remotion';
import { z } from 'zod';
import { audioSchema, resolveAudio } from './audio/config';
import { beatsOf } from './info/timeline';
import { InfoReelView } from './info/InfoReelView';
import { REELS_DE } from './info/reels.de';
import type { InfoReel } from './info/types';
import { FPS, HEIGHT, WIDTH } from './theme';
import { timeline } from './timing';
import type { VideoConfig } from './types';
import { VIDEOS } from './videos';
import { Video } from './Video';

// One composition per video and language (de-<id>, en-<id>), and one per extra hook variant
// (de-<id>--h2, de-<id>--h3) for A/B tests. German is the info-reel format (src/info/);
// the English set is the earlier screen-recording format (src/Video.tsx).
// `audio` is the video's config with its overrides applied (src/audio/config.ts); Studio shows it
// as controls (the schema), and a narrated reel's length follows its voice (calculateMetadata).
const id = (lang: string, video: string, hook: number) => `${lang}-${video}${hook ? `--h${hook + 1}` : ''}`;
const reelProps = z.object({ video: z.custom<InfoReel>(), hook: z.number(), audio: audioSchema });
const videoProps = z.object({ video: z.custom<VideoConfig>(), hook: z.number(), audio: audioSchema });

export const Root: React.FC = () => (
  <>
    {REELS_DE.flatMap((reel) => reel.hooks.map((_, hook) => (
      <Composition key={id('de', reel.id, hook)} id={id('de', reel.id, hook)} component={InfoReelView} schema={reelProps}
        durationInFrames={beatsOf(reel, hook).total} fps={FPS} width={WIDTH} height={HEIGHT}
        defaultProps={{ video: reel, hook, audio: resolveAudio(reel.audio) }}
        calculateMetadata={({ props }) => ({ durationInFrames: beatsOf(props.video, props.hook, props.audio).total })} />
    )))}
    {VIDEOS.flatMap((video) => video.hooks.map((_, hook) => (
      <Composition key={id(video.lang, video.id, hook)} id={id(video.lang, video.id, hook)} component={Video} schema={videoProps}
        durationInFrames={timeline(video).total} fps={FPS} width={WIDTH} height={HEIGHT}
        defaultProps={{ video, hook, audio: resolveAudio(video.audio) }} />
    )))}
  </>
);
