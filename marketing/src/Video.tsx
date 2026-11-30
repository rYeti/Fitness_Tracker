import React from 'react';
import { AbsoluteFill, Sequence } from 'remotion';
import './fonts';
import { type AudioConfig, resolveAudio, trackProblem } from './audio/config';
import { AudioManager } from './components/AudioManager';
import { AudioProblems, Captions } from './components/Captions';
import { LangContext } from './lang';
import { SceneView } from './scenes/SceneView';
import { timeline } from './timing';
import type { Scene, VideoConfig } from './types';

/** Points every capture at the video's language folder, so de and en share scene definitions. */
const inLang = (scene: Scene, lang: string): Scene => {
  const p = (shot: string) => `${lang}/${shot}`;
  const s = { ...scene } as Scene;
  if ('shot' in s && s.shot) (s as { shot: string }).shot = p(s.shot);
  if (s.type === 'compare') s.right = { ...s.right, shot: p(s.right.shot) };
  if (s.type === 'split') { s.left = { ...s.left, shot: p(s.left.shot) }; s.right = { ...s.right, shot: p(s.right.shot) }; }
  if (s.type === 'montage') s.shots = s.shots.map((m) => ({ ...m, shot: p(m.shot) }));
  return s;
};

/** The video's first capture: blurred, it is the background of every text-only beat. */
const firstShot = (scenes: Scene[]) => {
  for (const s of scenes) {
    if ('shot' in s && s.shot) return s.shot;
    if (s.type === 'compare') return s.right.shot;
    if (s.type === 'split') return s.left.shot;
    if (s.type === 'montage') return s.shots[0].shot;
  }
  return undefined;
};

/** One video, entirely from its config: the composition is the same code for every concept. */
export const Video: React.FC<{ video: VideoConfig; hook?: number; audio?: AudioConfig }> = ({ video, hook = 0, audio = resolveAudio(video.audio) }) => {
  // A hook variant swaps the first scene's text only, so variants differ in one thing (A/B hygiene).
  const scenes = video.scenes
    .map((s, i) => (i === 0 && s.type === 'hook' && video.hooks[hook] ? { ...s, text: video.hooks[hook] } : s))
    .map((s) => inLang(s, video.lang));
  const backdrop = firstShot(scenes);
  const { starts, total } = timeline({ ...video, scenes });
  const problems = [
    ...(audio.voiceoverEnabled ? ['the screen-recording set has no voice-over scripts'] : []),
    ...[trackProblem(audio)].filter((p): p is string => !!p),
  ];
  // Hard cuts between beats, the way people edit their own clips; no designed transitions.
  // Each new beat gets the small pop a text sticker makes in an editing app.
  return (
    <LangContext.Provider value={video.lang}>
      <AbsoluteFill style={{ background: '#000' }}>
        {scenes.map((scene, i) => (
          <Sequence key={i} from={starts[i]} durationInFrames={(starts[i + 1] ?? total) - starts[i]}>
            <SceneView scene={scene} backdrop={backdrop} />
            {scene.caption && <Captions text={scene.caption} />}
          </Sequence>
        ))}
        <AudioManager config={audio} voice={[]} sfx={starts.slice(1).map((s) => ({ from: s + 2, name: 'pop', volume: 0.35 }))} />
        <AudioProblems problems={problems} />
      </AbsoluteFill>
    </LangContext.Provider>
  );
};
