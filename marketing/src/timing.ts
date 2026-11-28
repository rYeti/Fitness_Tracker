import { FPS, TEMPO } from './theme';
import type { Scene, VideoConfig } from './types';

/** A scene's length in seconds: its own, or what its type needs at the video's tempo. */
export function sceneSeconds(scene: Scene, video: VideoConfig): number {
  if (scene.duration) return scene.duration;
  const beat = TEMPO[video.tempo];
  switch (scene.type) {
    case 'hook': return Math.max(2.4, beat) + (scene.sub ? 0.8 : 0); // a sub-line needs reading time (rule B3)
    case 'cta': return 2.8;
    case 'montage': return scene.shots.length * Math.max(1.1, beat * 0.6);
    case 'list': return 1.4 + scene.items.length * Math.max(1.6, beat * 0.8);
    case 'chaos': return Math.max(3.2, beat * 1.3);
    case 'counter': case 'macros': case 'compare': return Math.max(3.4, beat * 1.3);
    case 'desktop': case 'phone': case 'zoom': return Math.max(2.4, beat * 1.15);
    case 'statement': return Math.max(3.2, beat * 1.2);
    default: return beat;
  }
}

/** Start frame of every scene, plus the total, in frames. */
export function timeline(video: VideoConfig) {
  const starts: number[] = [];
  let at = 0;
  for (const s of video.scenes) { starts.push(at); at += Math.round(sceneSeconds(s, video) * FPS); }
  return { starts, total: at };
}
