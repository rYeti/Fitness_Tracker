import React from 'react';
import { Audio, interpolate, Sequence, staticFile, useVideoConfig } from 'remotion';
import type { VideoConfig } from '../types';

// The bed runs from frame 0 (no silent intro) and fades over the last second.
// A whoosh marks each cut, and number reveals and the CTA get a hit (retention-framework.md S2).
export const AudioManager: React.FC<{ video: VideoConfig; starts: number[] }> = ({ video, starts }) => {
  const { durationInFrames, fps } = useVideoConfig();
  return (
    <>
      <Audio src={staticFile(`audio/${video.music}.wav`)} volume={(f) =>
        interpolate(f, [0, durationInFrames - fps, durationInFrames], [0.48, 0.48, 0], { extrapolateRight: 'clamp' })} />
      {video.scenes.map((s, i) => {
        if (i === 0) return null;
        const sfx = s.type === 'counter' || s.type === 'cta' ? 'impact' : s.type === 'list' || s.type === 'macros' ? 'pop' : 'whoosh';
        return (
          <Sequence key={i} from={Math.max(0, starts[i] - 4)} durationInFrames={fps * 1.2} layout="none">
            <Audio src={staticFile(`audio/${sfx}.wav`)} volume={sfx === 'whoosh' ? 0.25 : 0.4} />
          </Sequence>
        );
      })}
    </>
  );
};
