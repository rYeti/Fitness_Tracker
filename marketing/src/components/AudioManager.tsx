import React from 'react';
import { Audio, interpolate, Sequence, staticFile, useVideoConfig } from 'remotion';
import type { VideoConfig } from '../types';

// The bed runs from frame 0 and fades over the last second; on TikTok and Reels a trending
// sound can replace it at upload. Each new beat gets the small pop a text sticker makes in
// an editing app; no whooshes or impact hits, which are what make a clip sound like an ad.
export const AudioManager: React.FC<{ video: VideoConfig; starts: number[] }> = ({ video, starts }) => {
  const { durationInFrames, fps } = useVideoConfig();
  return (
    <>
      <Audio src={staticFile(`audio/${video.music}.wav`)} volume={(f) =>
        interpolate(f, [0, durationInFrames - fps, durationInFrames], [0.5, 0.5, 0], { extrapolateRight: 'clamp' })} />
      {starts.slice(1).map((start, i) => (
        <Sequence key={i} from={start + 2} durationInFrames={Math.round(fps * 0.4)} layout="none">
          <Audio src={staticFile('audio/pop.wav')} volume={0.35} />
        </Sequence>
      ))}
    </>
  );
};
