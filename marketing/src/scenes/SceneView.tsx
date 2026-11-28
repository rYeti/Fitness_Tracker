import React from 'react';
import { AbsoluteFill, Img, useCurrentFrame, useVideoConfig } from 'remotion';
import { AnimatedCounter } from '../components/AnimatedCounter';
import { CENTER_Y, Label } from '../components/Captions';
import { enter } from '../components/motion';
import { NativeText } from '../components/NativeText';
import { Backdrop, ScreenRecording, shotSrc } from '../components/ScreenRecording';
import { FONTS, HEIGHT, SAFE, WIDTH } from '../theme';
import type { Scene, Shot } from '../types';

/** A block of text centred on the upper-middle line, where creators put the main line. */
const Middle: React.FC<{ children: React.ReactNode; y?: number }> = ({ children, y = CENTER_Y }) => (
  <div style={{ position: 'absolute', left: SAFE.left, right: SAFE.right, top: y, transform: 'translateY(-50%)' }}>{children}</div>
);

/** Lines that pop in one after another, each its own text box. */
const Lines: React.FC<{ lines: string[]; size?: number; gap?: number; every?: number }> = ({ lines, size = 64, gap = 18, every = 10 }) => (
  <>{lines.map((l, i) => <div key={i} style={{ marginBottom: gap }}><NativeText text={l} size={size} delay={i * every} /></div>)}</>
);

/** The opening: the line is on screen at frame 0 (rule O1), over the first screen recording. */
const Hook: React.FC<{ scene: Extract<Scene, { type: 'hook' }>; backdrop?: Shot }> = ({ scene, backdrop }) => (
  <AbsoluteFill>
    {scene.shot ? <ScreenRecording shot={scene.shot} dim={0.45} /> : <Backdrop shot={backdrop} />}
    <Middle>
      <NativeText text={scene.text} size={scene.text.length > 40 ? 64 : 72} />
      {scene.sub && <div style={{ marginTop: 28 }}><NativeText text={scene.sub} variant="stroke" size={46} delay={8} /></div>}
    </Middle>
  </AbsoluteFill>
);

/** An illustration of a coach's inbox, not a capture of any real app: it says so on screen. */
const Chaos: React.FC<{ title: string; messages: string[]; backdrop?: Shot }> = ({ title, messages, backdrop }) => {
  const { durationInFrames } = useVideoConfig();
  const f = useCurrentFrame();
  const every = Math.max(4, Math.floor((durationInFrames * 0.75) / messages.length));
  return (
    <AbsoluteFill>
      <Backdrop shot={backdrop} />
      <div style={{ position: 'absolute', top: SAFE.top + 30, left: SAFE.left, right: SAFE.right }}><NativeText text={title} size={56} /></div>
      {messages.map((m, i) => {
        const t = enter(f, i * every, 14);
        return (
          <div key={i} style={{
            position: 'absolute', left: SAFE.left + (i % 2 ? 300 : 0), top: 330 + i * 116, maxWidth: 560, padding: '22px 30px', borderRadius: 28, borderTopLeftRadius: 6,
            background: i % 3 === 0 ? '#DCF8C6' : '#FFFFFF', color: '#1C1C1C', fontFamily: FONTS.body, fontWeight: 500, fontSize: 40,
            boxShadow: '0 14px 40px rgba(0,0,0,0.35)', opacity: f < i * every ? 0 : 1, transform: `scale(${0.7 + 0.3 * t}) rotate(${((i % 5) - 2) * 2}deg)`,
          }}>{m}</div>
        );
      })}
      <div style={{ position: 'absolute', right: SAFE.right, top: SAFE.top - 40, fontFamily: FONTS.body, fontSize: 28, color: 'rgba(255,255,255,0.6)' }}>Illustration</div>
    </AbsoluteFill>
  );
};

/** Before as text, then a hard cut to after as the real screen. */
const Compare: React.FC<{ scene: Extract<Scene, { type: 'compare' }>; backdrop?: Shot }> = ({ scene, backdrop }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  if (f < durationInFrames * 0.45) {
    return (
      <AbsoluteFill>
        <Backdrop shot={backdrop} />
        <Middle><Lines lines={[scene.left.title, ...scene.left.lines.map((l) => `✕ ${l}`)]} size={58} every={6} /></Middle>
      </AbsoluteFill>
    );
  }
  return <AbsoluteFill><ScreenRecording shot={scene.right.shot} focus={scene.right.focus} /><Label text={scene.right.title} /></AbsoluteFill>;
};

/** Two captures side by side, each filling its half of the frame. */
const Split: React.FC<{ scene: Extract<Scene, { type: 'split' }> }> = ({ scene }) => (
  <AbsoluteFill style={{ flexDirection: 'row', background: '#000' }}>
    {[scene.left, scene.right].map((s, i) => (
      <div key={i} style={{ width: WIDTH / 2, height: HEIGHT, position: 'relative', overflow: 'hidden', borderLeft: i ? '4px solid #000' : undefined }}>
        <Img src={shotSrc(s.shot)} style={{ width: '100%', height: '100%', objectFit: 'cover', objectPosition: s.shot.includes('console-desktop') ? '22% top' : 'top' }} />
        <div style={{ position: 'absolute', top: SAFE.top + 40, left: 0, right: 0 }}><NativeText text={s.label} size={46} delay={i * 6} /></div>
      </div>
    ))}
  </AbsoluteFill>
);

/** Fast cuts between real screens, each named in a text box. */
const Montage: React.FC<{ shots: { shot: Shot; label: string }[] }> = ({ shots }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const each = durationInFrames / shots.length;
  const i = Math.min(shots.length - 1, Math.floor(f / each));
  return (
    <AbsoluteFill>
      <ScreenRecording shot={shots[i].shot} still />
      <Label key={i} text={shots[i].label} />
    </AbsoluteFill>
  );
};

export const SceneView: React.FC<{ scene: Scene; backdrop?: Shot }> = ({ scene, backdrop }) => {
  switch (scene.type) {
    case 'hook': return <Hook scene={scene} backdrop={backdrop} />;
    case 'statement': return <AbsoluteFill><Backdrop shot={backdrop} /><Middle><Lines lines={scene.lines} /></Middle></AbsoluteFill>;
    case 'phone': case 'desktop': case 'zoom':
      return <AbsoluteFill><ScreenRecording shot={scene.shot} focus={scene.focus} highlight={scene.highlight} />{scene.label && <Label text={scene.label} />}</AbsoluteFill>;
    case 'counter': return <AbsoluteFill><Backdrop shot={backdrop} /><Middle y={HEIGHT * 0.4}><AnimatedCounter {...scene} /></Middle></AbsoluteFill>;
    case 'list':
      return (
        <AbsoluteFill>
          <Backdrop shot={backdrop} />
          <Middle><Lines lines={[scene.title, ...scene.items]} size={58} every={Math.round(30 * 1.4)} /></Middle>
        </AbsoluteFill>
      );
    case 'compare': return <Compare scene={scene} backdrop={backdrop} />;
    case 'chaos': return <Chaos title={scene.title} messages={scene.messages} backdrop={backdrop} />;
    case 'split': return <Split scene={scene} />;
    case 'montage': return <Montage shots={scene.shots} />;
    case 'cta':
      return (
        <AbsoluteFill>
          <Backdrop shot={backdrop} />
          <Middle>
            <NativeText text={scene.line} size={64} />
            {scene.sub && <div style={{ marginTop: 30 }}><NativeText text={scene.sub} variant="stroke" size={42} delay={8} /></div>}
          </Middle>
        </AbsoluteFill>
      );
  }
};
