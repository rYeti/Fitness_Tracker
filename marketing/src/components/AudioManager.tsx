import React from 'react';
import { Audio, Sequence, staticFile, useVideoConfig } from 'remotion';
import { type AudioConfig, pickTrack, trackProblem } from '../audio/config';
import { musicGain } from '../audio/mix';

/** A narration line placed on the timeline: its file under public/ and where it starts and ends. */
export type VoiceCue = { from: number; frames: number; src: string };
/** A sound effect synthesised by scripts/make-audio.mjs (public/audio/<name>.wav). */
export type SfxName = 'pop' | 'clank' | 'ding' | 'whoosh' | 'click' | 'impact' | 'notify';
export type SfxCue = { from: number; name: SfxName; volume: number };

/**
 * Every sound a video makes, from one config (docs/marketing/video-engine.md §16): the voice as
 * generated (loudness was set offline, so it plays at 1), the music under it at the config's
 * volume with short fades and ducked wherever a line plays, and the effects the view asked for.
 * The view says what happens when; this decides what is heard.
 */
export const AudioManager: React.FC<{ config: AudioConfig; voice: VoiceCue[]; sfx: SfxCue[] }> = ({ config, voice, sfx }) => {
  const { durationInFrames, fps } = useVideoConfig();
  const track = config.musicEnabled && !trackProblem(config) ? pickTrack(config) : undefined;
  const spans = voice.map((v): [number, number] => [v.from, v.from + v.frames]);
  return (
    <>
      {track && (
        <Audio src={staticFile(track.file)} loop loopVolumeCurveBehavior="extend"
          volume={(f) => musicGain(f, durationInFrames, config.musicVolume, config.audioDucking && spans.length ? spans : null)} />
      )}
      {config.voiceoverEnabled && voice.map((v, i) => (
        <Sequence key={`v${i}`} from={v.from} durationInFrames={v.frames + fps} layout="none">
          <Audio src={staticFile(v.src)} />
        </Sequence>
      ))}
      {config.soundEffectsEnabled && sfx.map((s, i) => (
        <Sequence key={`s${i}`} from={s.from} durationInFrames={fps * 2} layout="none">
          <Audio src={staticFile(`audio/${s.name}.wav`)} volume={s.volume} />
        </Sequence>
      ))}
    </>
  );
};
