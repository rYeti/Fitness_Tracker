import React, { useContext } from 'react';
import { AbsoluteFill, Img, interpolate, useCurrentFrame, useVideoConfig } from 'remotion';
import { AnimatedCounter, ProgressAnimation } from '../components/AnimatedCounter';
import { AnimatedPhone, BrowserFrame, shotSrc } from '../components/AnimatedPhone';
import { CTA } from '../components/CTA';
import { FeatureHighlight } from '../components/Captions';
import { KineticTypography } from '../components/KineticTypography';
import { ease, enter, progress } from '../components/motion';
import { ImgCrop, ratioOf, ScreenshotShowcase } from '../components/ScreenshotShowcase';
import { LangContext, useNumber } from '../lang';
import { COLORS, FONTS, HEIGHT, SAFE, WIDTH, type Style } from '../theme';
import type { Scene } from '../types';

const Pad: React.FC<{ children: React.ReactNode; top?: number }> = ({ children, top = SAFE.top + 60 }) => (
  <div style={{ position: 'absolute', left: SAFE.left, right: SAFE.right, top }}>{children}</div>
);

/** The opening: the claim is fully on screen within ~0.5 s (rules O1–O2), a real screen peeks in under it. */
const VideoHook: React.FC<{ scene: Extract<Scene, { type: 'hook' }>; style: Style }> = ({ scene, style }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const peekT = ease(progress(f, 6, durationInFrames));
  return (
    <AbsoluteFill>
      {scene.peek && (
        <div style={{
          position: 'absolute', left: WIDTH / 2 - 330, top: interpolate(peekT, [0, 1], [HEIGHT * 0.86, HEIGHT * 0.56]), width: 660, height: 1400,
          borderRadius: 70, overflow: 'hidden', border: '14px solid #0B0B0B', boxShadow: '0 -20px 120px rgba(255,107,62,0.35)',
          transform: `rotate(${interpolate(peekT, [0, 1], [-6, -2])}deg)`,
        }}>
          <Img src={shotSrc(scene.peek)} style={{ width: '100%', height: '100%', objectFit: 'cover', objectPosition: 'top left' }} />
        </div>
      )}
      <Pad top={SAFE.top + 70}>
        {/* delay -10: the words are already landing on frame 0 (rule O1) */}
        <KineticTypography text={scene.text} emphasis={scene.emphasis} style={style} size={scene.text.length > 38 ? 100 : 118} delay={-10} />
        {scene.sub && (
          <div style={{ fontFamily: FONTS.body, fontWeight: 600, fontSize: 50, color: style.muted, marginTop: 34, opacity: enter(f, 10), lineHeight: 1.2 }}>{scene.sub}</div>
        )}
      </Pad>
    </AbsoluteFill>
  );
};

const Statement: React.FC<{ lines: string[]; emphasis?: string; style: Style }> = ({ lines, emphasis, style }) => (
  <AbsoluteFill style={{ justifyContent: 'center', paddingBottom: 260 }}>
    <div style={{ padding: `0 ${SAFE.right}px 0 ${SAFE.left}px` }}>
      {lines.map((l, i) => (
        <div key={i} style={{ marginBottom: 26 }}>
          <KineticTypography text={l} emphasis={emphasis} style={style} size={96} delay={i * 10} />
        </div>
      ))}
    </div>
  </AbsoluteFill>
);

const ListScene: React.FC<{ title: string; items: string[]; style: Style }> = ({ title, items, style }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const step = (durationInFrames * 0.7) / items.length;
  return (
    <Pad>
      <div style={{ fontFamily: FONTS.heading, fontWeight: 700, fontSize: 72, color: style.ink, marginBottom: 60, opacity: enter(f, 0) }}>{title}</div>
      {items.map((it, i) => {
        const t = enter(f, 8 + i * step);
        const active = f >= 8 + i * step && (i === items.length - 1 || f < 8 + (i + 1) * step);
        return (
          <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 34, marginBottom: 44, opacity: t * (active ? 1 : 0.55), transform: `translateX(${(1 - t) * 80}px)` }}>
            <div style={{ minWidth: 104, height: 104, borderRadius: 26, background: active ? COLORS.orangeFill : 'rgba(127,127,127,0.25)', color: COLORS.white, fontFamily: FONTS.heading, fontWeight: 700, fontSize: 58, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{i + 1}</div>
            <div style={{ fontFamily: FONTS.heading, fontWeight: 600, fontSize: 58, color: style.ink, lineHeight: 1.15 }}>{it}</div>
          </div>
        );
      })}
    </Pad>
  );
};

/** An illustration of a coach's inbox, not a capture of any real app: it says so on screen. */
const Chaos: React.FC<{ title: string; messages: string[]; style: Style }> = ({ title, messages, style }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const every = Math.max(4, Math.floor((durationInFrames * 0.75) / messages.length));
  return (
    <AbsoluteFill>
      <Pad><div style={{ fontFamily: FONTS.heading, fontWeight: 700, fontSize: 70, color: style.ink }}>{title}</div></Pad>
      {messages.map((m, i) => {
        const t = enter(f, i * every, 14);
        const x = i % 2 ? 300 : 0, y = 320 + i * 116; // the last bubble stays clear of the caption
        return (
          <div key={i} style={{
            position: 'absolute', left: SAFE.left + x, top: y, maxWidth: 560, padding: '22px 30px', borderRadius: 28, borderTopLeftRadius: 6,
            background: i % 3 === 0 ? '#DCF8C6' : '#FFFFFF', color: '#1C1C1C', fontFamily: FONTS.body, fontWeight: 500, fontSize: 40,
            boxShadow: '0 14px 40px rgba(0,0,0,0.35)', opacity: t, transform: `scale(${0.7 + 0.3 * t}) rotate(${((i % 5) - 2) * 2}deg)`,
          }}>{m}</div>
        );
      })}
      <div style={{ position: 'absolute', right: SAFE.right, top: SAFE.top, fontFamily: FONTS.body, fontSize: 28, color: style.muted }}>Illustration</div>
    </AbsoluteFill>
  );
};

const Compare: React.FC<{ scene: Extract<Scene, { type: 'compare' }>; style: Style }> = ({ scene, style }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const swap = ease(progress(f, durationInFrames * 0.35, durationInFrames * 0.5));
  const focus = scene.right.focus ?? { x: 0, y: 0, w: 1, h: 1 };
  const cardW = Math.min(WIDTH - 120, 520 / ((focus.h * ratioOf(scene.right.shot)) / focus.w)); // ends above the caption
  return (
    <AbsoluteFill>
      <Pad>
        <div style={{ opacity: 1 - swap * 0.75, transform: `scale(${1 - swap * 0.15})`, transformOrigin: 'top left' }}>
          <div style={{ fontFamily: FONTS.heading, fontWeight: 700, fontSize: 64, color: style.muted, marginBottom: 24 }}>{scene.left.title}</div>
          {scene.left.lines.map((l, i) => (
            <div key={i} style={{ fontFamily: FONTS.body, fontWeight: 600, fontSize: 48, color: style.ink, marginBottom: 18, opacity: enter(f, 4 + i * 5), textDecoration: swap > 0.5 ? 'line-through' : 'none', textDecorationColor: COLORS.bad }}>✕ {l}</div>
          ))}
        </div>
      </Pad>
      <div style={{ position: 'absolute', left: 60, right: 60, top: 700, opacity: swap, transform: `translateY(${(1 - swap) * 200}px)` }}>
        <div style={{ fontFamily: FONTS.heading, fontWeight: 700, fontSize: 64, color: style.accent, marginBottom: 24 }}>{scene.right.title}</div>
        <div style={{ borderRadius: 30, overflow: 'hidden', boxShadow: '0 30px 90px rgba(0,0,0,0.45)', width: 'fit-content', margin: '0 auto' }}>
          <ImgCrop shot={scene.right.shot} focus={focus} unit={cardW / focus.w} />
        </div>
      </div>
    </AbsoluteFill>
  );
};

const Split: React.FC<{ scene: Extract<Scene, { type: 'split' }>; style: Style }> = ({ scene, style }) => {
  const f = useCurrentFrame();
  const side = (s: { label: string; shot: string }, i: number) => {
    const t = enter(f, i * 8);
    const desktop = s.shot.includes('console-desktop');
    return (
      <div style={{ width: 450, opacity: t, transform: `translateY(${(1 - t) * 160}px)` }}>
        <div style={{ fontFamily: FONTS.heading, fontWeight: 700, fontSize: 50, color: i ? style.accent : style.ink, marginBottom: 26, textAlign: 'center' }}>{s.label}</div>
        <div style={{ borderRadius: desktop ? 18 : 46, overflow: 'hidden', border: '10px solid #0B0B0B', height: 900, boxShadow: '0 30px 80px rgba(0,0,0,0.5)' }}>
          <Img src={shotSrc(s.shot)} style={{ width: '100%', height: '100%', objectFit: 'cover', objectPosition: desktop ? '22% top' : 'top' }} />
        </div>
      </div>
    );
  };
  return (
    <AbsoluteFill style={{ flexDirection: 'row', justifyContent: 'center', gap: 40, paddingTop: SAFE.top + 70 }}>
      {side(scene.left, 0)}{side(scene.right, 1)}
    </AbsoluteFill>
  );
};

const Montage: React.FC<{ shots: { shot: string; label: string }[]; style: Style }> = ({ shots, style }) => {
  const f = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const each = durationInFrames / shots.length;
  const i = Math.min(shots.length - 1, Math.floor(f / each));
  const local = f - i * each;
  const { shot, label } = shots[i];
  const desktop = shot.includes('console-desktop');
  const t = enter(local, 0, 20);
  return (
    <AbsoluteFill>
      <div style={{
        position: 'absolute', left: desktop ? 40 : WIDTH / 2 - 330, top: desktop ? 640 : 330, width: desktop ? WIDTH - 80 : 660, height: desktop ? (WIDTH - 80) / 1.6 : 1393,
        borderRadius: desktop ? 20 : 70, overflow: 'hidden', border: '12px solid #0B0B0B', boxShadow: '0 30px 100px rgba(0,0,0,0.5)',
        transform: `scale(${1.12 - 0.12 * t + local * 0.0015}) rotate(${(i % 2 ? 1 : -1) * (1 - t) * 4}deg)`,
      }}>
        <Img src={shotSrc(shot)} style={{ width: '100%', height: '100%', objectFit: 'cover', objectPosition: 'top' }} />
      </div>
      <FeatureHighlight text={label} style={style} top={SAFE.top + 20} />
    </AbsoluteFill>
  );
};

const Macros: React.FC<{ scene: Extract<Scene, { type: 'macros' }>; style: Style }> = ({ scene, style }) => {
  const f = useCurrentFrame();
  const fmt = useNumber();
  const de = useContext(LangContext) === 'de';
  const t = ease(progress(f, 4, 40));
  const r = 210, c = 2 * Math.PI * r, pct = Math.min(1, scene.kcal / scene.target);
  return (
    <Pad top={SAFE.top + 40}>
      <div style={{ display: 'flex', justifyContent: 'center', position: 'relative', height: 520 }}>
        <svg width={520} height={520} viewBox="0 0 520 520">
          <circle cx={260} cy={260} r={r} stroke="rgba(127,127,127,0.25)" strokeWidth={44} fill="none" />
          <circle cx={260} cy={260} r={r} stroke={COLORS.orange} strokeWidth={44} fill="none" strokeLinecap="round"
            strokeDasharray={c} strokeDashoffset={c * (1 - pct * t)} transform="rotate(-90 260 260)" />
        </svg>
        <div style={{ position: 'absolute', top: 170, width: '100%', textAlign: 'center' }}>
          <div style={{ fontFamily: FONTS.heading, fontWeight: 700, fontSize: 120, color: style.ink }}>{fmt(scene.kcal * t)}</div>
          <div style={{ fontFamily: FONTS.body, fontWeight: 600, fontSize: 40, color: style.muted }}>{de ? 'von' : 'of'} {fmt(scene.target)} kcal</div>
        </div>
      </div>
      <div style={{ marginTop: 60 }}>
        <ProgressAnimation label="Protein" value={scene.protein} max={scene.protein * 1.15} color={COLORS.protein} style={style} delay={14} />
        <ProgressAnimation label={de ? 'Kohlenhydrate' : 'Carbs'} value={scene.carbs} max={scene.carbs * 1.25} color={COLORS.carbs} style={style} delay={22} />
        <ProgressAnimation label={de ? 'Fett' : 'Fat'} value={scene.fat} max={scene.fat * 1.3} color={COLORS.fat} style={style} delay={30} />
      </div>
      <div style={{ fontFamily: FONTS.body, fontWeight: 600, fontSize: 34, color: style.muted, textAlign: 'center' }}>{scene.label}</div>
    </Pad>
  );
};

export const SceneView: React.FC<{ scene: Scene; style: Style }> = ({ scene, style }) => {
  switch (scene.type) {
    case 'hook': return <VideoHook scene={scene} style={style} />;
    case 'statement': return <Statement lines={scene.lines} emphasis={scene.emphasis} style={style} />;
    // Labels are drawn after the device, so a camera push never covers them.
    case 'phone': return <><AnimatedPhone shot={scene.shot} focus={scene.focus} highlight={scene.highlight} tilt={scene.tilt} />{scene.label && <FeatureHighlight text={scene.label} style={style} />}</>;
    case 'desktop': return <><BrowserFrame shot={scene.shot} focus={scene.focus} highlight={scene.highlight} />{scene.label && <FeatureHighlight text={scene.label} style={style} />}</>;
    case 'zoom': return <><ScreenshotShowcase shot={scene.shot} focus={scene.focus} />{scene.label && <FeatureHighlight text={scene.label} style={style} />}</>;
    case 'counter': return <AbsoluteFill style={{ justifyContent: 'center', paddingBottom: 300 }}><AnimatedCounter {...scene} style={style} /></AbsoluteFill>;
    case 'list': return <ListScene title={scene.title} items={scene.items} style={style} />;
    case 'compare': return <Compare scene={scene} style={style} />;
    case 'chaos': return <Chaos title={scene.title} messages={scene.messages} style={style} />;
    case 'split': return <Split scene={scene} style={style} />;
    case 'montage': return <Montage shots={scene.shots} style={style} />;
    case 'macros': return <Macros scene={scene} style={style} />;
    case 'cta': return <CTA line={scene.line} sub={scene.sub} style={style} />;
  }
};
