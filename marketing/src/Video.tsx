import React from 'react';
import { AbsoluteFill, Sequence } from 'remotion';
import './fonts';
import { AudioManager } from './components/AudioManager';
import { BackgroundEffects } from './components/BackgroundEffects';
import { Captions } from './components/Captions';
import { SceneTransition } from './components/SceneTransition';
import { SceneView } from './scenes/SceneView';
import { STYLES } from './theme';
import { LangContext } from './lang';
import { timeline } from './timing';
import type { Scene, VideoConfig } from './types';

/** Points every capture at the video's language folder, so de and en share scene definitions. */
const inLang = (scene: Scene, lang: string): Scene => {
  const p = (shot: string) => `${lang}/${shot}`;
  const s = { ...scene } as Record<string, unknown> & Scene;
  if ('shot' in s && s.shot) (s as { shot: string }).shot = p(s.shot as string);
  if (s.type === 'hook' && s.peek) s.peek = p(s.peek);
  if (s.type === 'compare') s.right = { ...s.right, shot: p(s.right.shot) };
  if (s.type === 'split') { s.left = { ...s.left, shot: p(s.left.shot) }; s.right = { ...s.right, shot: p(s.right.shot) }; }
  if (s.type === 'montage') s.shots = s.shots.map((m) => ({ ...m, shot: p(m.shot) }));
  return s;
};

/** One video, entirely from its config: the composition is the same code for every concept. */
export const Video: React.FC<{ video: VideoConfig; hook?: number }> = ({ video, hook = 0 }) => {
  const style = STYLES[video.style];
  // A hook variant swaps the first scene's text only, so variants differ in one thing (A/B hygiene).
  const scenes = video.scenes
    .map((s, i) => (i === 0 && s.type === 'hook' && video.hooks[hook] ? { ...s, text: video.hooks[hook] } : s))
    .map((s) => inLang(s, video.lang));
  const v = { ...video, scenes };
  const { starts, total } = timeline(v);
  return (
    <LangContext.Provider value={video.lang}>
    <AbsoluteFill>
      <BackgroundEffects name={video.style} style={style} />
      {scenes.map((scene, i) => (
        <Sequence key={i} from={starts[i]} durationInFrames={(starts[i + 1] ?? total) - starts[i]}>
          <SceneTransition kind={style.enter} first={i === 0}>
            <SceneView scene={scene} style={style} />
            {scene.caption && <Captions text={scene.caption} style={style} />}
          </SceneTransition>
        </Sequence>
      ))}
      <AudioManager video={v} starts={starts} />
    </AbsoluteFill>
    </LangContext.Provider>
  );
};
