import React, { useContext } from 'react';
import { AbsoluteFill, Audio, Img, interpolate, Sequence, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import '../fonts';
import { ratioOf, shotSrc } from '../components/ScreenRecording';
import { enter } from '../components/motion';
import { LangContext, useNumber } from '../lang';
import { SAFE, WIDTH } from '../theme';
import { beatsOf, type Beat, voiceKey } from './timeline';
import manifest from './voice-manifest.json';
import type { Chapter, InfoReel, Item } from './types';

// The look of a fitness explainer, built from what fitness content is made of
// (docs/marketing/video-engine.md §9): a training log filled in row by row (a tick, the
// exercise, its sets × reps), foods with a protein bar in the app's protein red, a big
// number, the phone screen itself, and a stamp for the takeaway. A plain dark background
// with no motif; poster-style condensed headings. The handle is the only brand mark.
export const HANDLE = '@forgeform'; // placeholder: the account's real handle once it exists
const C = { orange: '#FF7A4D', fill: '#B24B2B', green: '#4ADE80', red: '#FF5A5F', blue: '#5BC0FF', protein: '#E53935', ink: '#FFFFFF', muted: 'rgba(255,255,255,0.62)' };
const ANTON = 'Anton, Montserrat, sans-serif';
const SANS = 'Montserrat, sans-serif';
const W = WIDTH - SAFE.left - SAFE.right;

/** "{y:20 g} Protein" with each marked word in its colour (y = orange, the accent). */
const Marked: React.FC<{ text: string }> = ({ text }) => (
  <>{text.split(/(\{[ygrb]:[^}]*\})/g).filter(Boolean).map((p, i) => {
    const m = p.match(/^\{([ygrb]):(.*)\}$/);
    return m ? <span key={i} style={{ color: { y: C.orange, g: C.green, r: C.red, b: C.blue }[m[1] as 'y'] }}>{m[2]}</span> : <span key={i}>{p}</span>;
  })}</>
);

const Background: React.FC = () => <AbsoluteFill style={{ background: 'radial-gradient(ellipse at 50% 35%, #1d1d1f 0%, #121213 60%, #0a0a0a 100%)' }} />;

/** Handle and series, and under them how far through the reel we are, like a story's bar. */
const Header: React.FC<{ series: string; progress: number }> = ({ series, progress }) => (
  <div style={{ position: 'absolute', top: SAFE.top, left: SAFE.left, right: SAFE.right }}>
    <div style={{ fontFamily: SANS, fontWeight: 700, fontSize: 28, color: C.muted, letterSpacing: 1 }}>{HANDLE} · <span style={{ color: C.ink }}>{series}</span></div>
    <div style={{ marginTop: 14, height: 6, borderRadius: 3, background: 'rgba(255,255,255,0.15)' }}>
      <div style={{ width: `${progress * 100}%`, height: '100%', borderRadius: 3, background: C.orange }} />
    </div>
  </div>
);

const Heading: React.FC<{ chapter: Chapter }> = ({ chapter }) => (
  <div style={{ position: 'absolute', top: SAFE.top + 70, left: SAFE.left, right: SAFE.right }}>
    <div style={{ fontFamily: ANTON, fontSize: 46, color: C.orange, letterSpacing: 2, textTransform: 'uppercase' }}>{chapter.heading}</div>
    {chapter.tag && <div style={{ fontFamily: ANTON, fontSize: 104, lineHeight: 1, color: C.ink, textTransform: 'uppercase' }}>{chapter.tag}</div>}
  </div>
);

/** A tick that draws itself as the row lands, like a set being logged. */
const Tick: React.FC<{ t: number }> = ({ t }) => (
  <svg width={64} height={64} viewBox="0 0 56 56" style={{ flexShrink: 0 }}>
    <circle cx={28} cy={28} r={25} fill={t > 0.5 ? C.fill : 'none'} stroke={C.orange} strokeWidth={4} />
    <path d="M16 29 l8 8 l16 -18" fill="none" stroke="#fff" strokeWidth={5} strokeLinecap="round" strokeLinejoin="round" strokeDasharray={40} strokeDashoffset={40 * (1 - t)} />
  </svg>
);

/** One log row: tick, what it is, and its number on the right. */
const Row: React.FC<{ item: Exclude<Item, { kind: 'screen' }>; t: number; compact?: boolean }> = ({ item, t, compact }) => {
  const fmt = useNumber();
  const name = item.kind === 'stat' ? item.label : item.name;
  const sub = item.kind === 'exercise' ? item.muscle : item.kind === 'food' ? `${fmt(item.grams)} g · ${fmt(item.kcal)} kcal` : undefined;
  const value = item.kind === 'exercise' ? item.dose : item.kind === 'food' ? `${fmt(item.protein, 1)} g` : item.value;
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 26, padding: compact ? '22px 28px' : '30px 32px', borderRadius: 22, background: 'rgba(255,255,255,0.08)',
      borderLeft: `8px solid ${C.orange}`, opacity: Math.min(1, t * 2), transform: `translateX(${(1 - t) * -70}px)` }}>
      <Tick t={t} />
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontFamily: SANS, fontWeight: 700, fontSize: compact ? 46 : 54, color: C.ink, lineHeight: 1.1 }}>{name}</div>
        {sub && <div style={{ fontFamily: SANS, fontWeight: 600, fontSize: compact ? 30 : 34, color: C.muted, marginTop: 6 }}>{sub}</div>}
        {item.kind === 'food' && (
          <div style={{ marginTop: 12, height: 12, borderRadius: 6, background: 'rgba(255,255,255,0.12)' }}>
            <div style={{ width: `${Math.min(1, item.protein / 30) * 100 * t}%`, height: '100%', borderRadius: 6, background: C.protein }} />
          </div>
        )}
      </div>
      <div style={{ fontFamily: ANTON, fontSize: compact ? 64 : 80, color: C.orange, whiteSpace: 'nowrap', textAlign: 'right', lineHeight: 1 }}>
        {value}{item.kind === 'food' && <div style={{ fontFamily: SANS, fontWeight: 700, fontSize: 24, color: C.muted, marginTop: 4 }}>Protein</div>}
      </div>
    </div>
  );
};

/** A number on its own, scoreboard size. */
const BigStat: React.FC<{ item: Extract<Item, { kind: 'stat' }>; t: number }> = ({ item, t }) => (
  <div style={{ textAlign: 'center', transform: `scale(${0.85 + 0.15 * t})`, opacity: Math.min(1, t * 2) }}>
    <div style={{ fontFamily: ANTON, fontSize: 240, lineHeight: 1, color: C.orange }}>{item.value}</div>
    <div style={{ fontFamily: SANS, fontWeight: 700, fontSize: 48, color: C.ink, marginTop: 10 }}>{item.label}</div>
  </div>
);

/**
 * Every app moment looks the same: a phone running ForgeForm, its screen scrolling to the part
 * that matters, which gets an outline, and under it the app's icon and name. A cropped fragment
 * of a screen doesn't read as an app; the phone and the name do (owner's review, 28 Nov 2026).
 */
const Phone: React.FC<{ item: Extract<Item, { kind: 'screen' }>; t: number; since: number }> = ({ item, t, since }) => {
  const lang = useContext(LangContext);
  const shot = `${lang}/${item.shot}`;
  const r = ratioOf(shot);
  // The phone takes whatever height the chapter leaves, so everything below is a fraction of the
  // capture: the screen shows SEEN of its height (a modern phone's 1 : 2.08), scrolled to the focus.
  const SEEN = Math.min(1, 2.08 / r);
  const focusMid = item.focus.y + item.focus.h / 2;
  const target = Math.max(0, Math.min(1 - SEEN, focusMid - SEEN / 2));
  const scrolled = target * interpolate(since, [6, 30], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' }); // the screen scrolls to it, as a person would
  const ring = enter(since, 26, 16);
  const app = item.label ?? (item.shot.startsWith('console') ? 'ForgeForm · Trainer-Konsole' : 'ForgeForm');
  const pct = (v: number) => `${v * 100}%`;
  return (
    <div style={{ flex: '1 1 0', minHeight: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 22, opacity: Math.min(1, t * 2), transform: `translateY(${(1 - t) * 80}px)` }}>
      <div style={{ flex: '1 1 0', minHeight: 0, display: 'flex', borderRadius: 64, background: '#050505', padding: 14, boxShadow: '0 30px 80px rgba(0,0,0,0.7), inset 0 0 0 3px #2a2a2c' }}>
        <div style={{ height: '100%', aspectRatio: `1 / 2.08`, borderRadius: 52, overflow: 'hidden', position: 'relative', background: '#fff' }}>
          <div style={{ position: 'absolute', left: 0, top: 0, width: '100%', aspectRatio: `1 / ${r}`, transform: `translateY(${pct(-scrolled)})` }}>
            <Img src={shotSrc(shot)} style={{ width: '100%', height: '100%', display: 'block' }} />
            <div style={{ position: 'absolute', left: `calc(${pct(item.focus.x)} + 6px)`, width: `calc(${pct(item.focus.w)} - 12px)`, top: pct(item.focus.y), height: pct(item.focus.h),
              border: `5px solid ${C.orange}`, borderRadius: 18, opacity: ring, boxShadow: `0 0 0 ${6 * (1 - ring)}px rgba(255,122,77,0.4)` }} />
          </div>
        </div>
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
        <Img src={staticFile('brand/app_icon.png')} style={{ width: 54, height: 54, borderRadius: 13 }} />
        <span style={{ fontFamily: SANS, fontWeight: 700, fontSize: 32, color: C.ink }}>{app}</span>
      </div>
    </div>
  );
};

/** A desktop capture in a browser window at the console's address: the same app, at a desk. */
const Browser: React.FC<{ item: Extract<Item, { kind: 'screen' }>; t: number; since: number }> = ({ item, t, since }) => {
  const lang = useContext(LangContext);
  const shot = `${lang}/${item.shot}`;
  const r = ratioOf(shot);
  const pct = (v: number) => `${v * 100}%`;
  // The window is shown whole first, so it reads as a browser, then zooms toward the focus as
  // a person would (Ctrl +); the address bar stays put.
  const zoom = 1 + (Math.min(1.9, 0.75 / item.focus.w) - 1) * interpolate(since, [24, 60], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });
  const ring = enter(since, 20, 16);
  const origin = `${pct(item.focus.x + item.focus.w / 2)} ${pct(item.focus.y + item.focus.h / 2)}`;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 22, opacity: Math.min(1, t * 2), transform: `translateY(${(1 - t) * 80}px)` }}>
      <div style={{ width: '100%', borderRadius: 18, overflow: 'hidden', background: '#2a2a2c', boxShadow: '0 30px 80px rgba(0,0,0,0.7), inset 0 0 0 2px #3a3a3c' }}>
        <div style={{ height: 64, display: 'flex', alignItems: 'center', gap: 12, padding: '0 20px' }}>
          {['#ff5f57', '#febc2e', '#28c840'].map((c) => <div key={c} style={{ width: 16, height: 16, borderRadius: 8, background: c }} />)}
          <div style={{ flex: 1, marginLeft: 16, height: 40, borderRadius: 20, background: '#1a1a1c', display: 'flex', alignItems: 'center', padding: '0 20px', gap: 10,
            fontFamily: SANS, fontWeight: 600, fontSize: 24, color: '#d8d8d8' }}>
            <svg width="18" height="22" viewBox="0 0 18 22"><rect x="1" y="9" width="16" height="12" rx="3" fill="#bdbdbd" /><path d="M4.5 9V6.5a4.5 4.5 0 0 1 9 0V9" stroke="#bdbdbd" strokeWidth="2.5" fill="none" /></svg>app.forgeform.de
          </div>
        </div>
        <div style={{ width: '100%', aspectRatio: `1 / ${r}`, overflow: 'hidden', position: 'relative', background: '#fff' }}>
          <div style={{ position: 'absolute', inset: 0, transform: `scale(${zoom})`, transformOrigin: origin }}>
            <Img src={shotSrc(shot)} style={{ width: '100%', height: '100%', display: 'block' }} />
            <div style={{ position: 'absolute', left: pct(item.focus.x), width: pct(item.focus.w), top: pct(item.focus.y), height: pct(item.focus.h),
              border: `${5 / zoom}px solid ${C.orange}`, borderRadius: 12 / zoom, opacity: ring }} />
          </div>
        </div>
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
        <Img src={staticFile('brand/app_icon.png')} style={{ width: 54, height: 54, borderRadius: 13 }} />
        <span style={{ fontFamily: SANS, fontWeight: 700, fontSize: 32, color: C.ink }}>{item.label ?? 'ForgeForm · Trainer-Konsole im Browser'}</span>
      </div>
    </div>
  );
};

/** The chapter so far: its rows (or a big number, or a screen), then lines, notes and the stamp. */
const Body: React.FC<{ chapter: Chapter; upTo: number; since: (step: number) => number }> = ({ chapter, upTo, since }) => {
  // Every step is laid out from the start (later ones invisible), so the log is centred at its
  // finished size and rows appear in place instead of pushing the block around.
  const steps = chapter.steps.map((s, i) => ({ ...s, i }));
  const items = chapter.steps.filter((s) => s.item);
  const onlyStat = items.length === 1 && items[0].item!.kind === 'stat';
  const compact = items.length > 3;
  return (
    <div style={{ position: 'absolute', top: chapter.tag ? 440 : 360, bottom: SAFE.bottom + 20, left: SAFE.left, right: SAFE.right, display: 'flex', flexDirection: 'column', justifyContent: 'center', gap: 26 }}>
      {steps.map((s) => {
        const t = s.i > upTo ? 0 : enter(since(s.i), 0, 16);
        return (
          <div key={s.i} style={{ display: 'contents', visibility: s.i > upTo ? 'hidden' : 'visible' }}>
            {s.item && (s.item.kind === 'screen' ? (s.item.shot.startsWith('console-desktop') ? <Browser item={s.item} t={t} since={since(s.i)} /> : <Phone item={s.item} t={t} since={since(s.i)} />)
              : onlyStat && s.item.kind === 'stat' ? <BigStat item={s.item} t={t} /> : <Row item={s.item} t={t} compact={compact} />)}
            {s.line && <div style={{ fontFamily: ANTON, fontSize: items.length ? 70 : 96, lineHeight: 1.15, color: C.ink, textTransform: 'uppercase', marginTop: 14, opacity: Math.min(1, t * 2) }}><Marked text={s.line} /></div>}
            {s.note && <div style={{ fontFamily: SANS, fontWeight: 600, fontSize: 32, color: C.muted, opacity: t }}>{s.note}</div>}
            {s.callout && (
              <div style={{ alignSelf: 'flex-start', marginTop: 16, padding: '12px 40px', borderRadius: 16, background: C.fill, fontFamily: ANTON, fontSize: 92, color: '#fff',
                textTransform: 'uppercase', transform: `rotate(-2deg) scale(${1.3 - 0.3 * t})`, opacity: Math.min(1, t * 3), boxShadow: '0 16px 40px rgba(0,0,0,0.5)' }}>
                {/* white on the orange fill: marked words keep their emphasis by weight of the stamp, not colour (contrast) */}
                {s.callout.replace(/\{[ygrb]:([^}]*)\}/g, '$1')}
              </div>
            )}
          </div>
        );
      })}
    </div>
  );
};

const Intro: React.FC<{ reel: InfoReel; promise: string; step: number; since: number }> = ({ reel, promise, step, since }) => {
  const size = Math.min(150, W / (reel.intro.title.length * 0.5)); // a long German compound stays on one line
  return (
    <div style={{ position: 'absolute', top: SAFE.top + 90, left: SAFE.left, right: SAFE.right }}>
      <div style={{ fontFamily: ANTON, fontSize: 52, color: C.orange, textTransform: 'uppercase', letterSpacing: 2 }}>{reel.intro.tag}</div>
      <div style={{ fontFamily: ANTON, fontSize: size, lineHeight: 1, color: C.ink, textTransform: 'uppercase' }}>{reel.intro.title}</div>
      {reel.intro.items && (
        <div style={{ marginTop: 50, display: 'flex', flexDirection: 'column', gap: 18 }}>
          {reel.intro.items.map((it, i) => it.kind !== 'screen' && <Row key={i} item={it} t={1} compact />)}
        </div>
      )}
      {step >= 1 && (
        <div style={{ marginTop: 50, fontFamily: ANTON, fontSize: 70, lineHeight: 1.15, color: C.ink, textTransform: 'uppercase', opacity: Math.min(1, enter(since, 0, 14) * 2) }}>
          <Marked text={promise} />
          <div style={{ marginTop: 14, width: 220 * enter(since, 4, 14), height: 10, borderRadius: 5, background: C.orange }} />
        </div>
      )}
    </div>
  );
};

/** The ending: the question, and the word to comment shown as a comment would look. */
const Outro: React.FC<{ reel: InfoReel; since: number }> = ({ reel, since }) => {
  const t = enter(since, 4, 14);
  return (
    <div style={{ position: 'absolute', top: 560, left: SAFE.left, right: SAFE.right }}>
      <div style={{ fontFamily: ANTON, fontSize: 84, lineHeight: 1.1, color: C.ink, textTransform: 'uppercase' }}><Marked text={reel.outro.ask} /></div>
      {reel.outro.keyword && (
        <div style={{ marginTop: 44, display: 'flex', alignItems: 'center', gap: 22, opacity: Math.min(1, t * 2), transform: `translateY(${(1 - t) * 40}px)` }}>
          <div style={{ width: 84, height: 84, borderRadius: 42, background: '#3a3a3d', flexShrink: 0 }} />
          <div style={{ background: '#fff', borderRadius: 30, borderTopLeftRadius: 6, padding: '18px 34px' }}>
            <div style={{ fontFamily: SANS, fontWeight: 600, fontSize: 26, color: '#777' }}>du · jetzt</div>
            <div style={{ fontFamily: ANTON, fontSize: 84, color: '#111', lineHeight: 1.05, textTransform: 'uppercase' }}>{reel.outro.keyword}</div>
          </div>
        </div>
      )}
      <div style={{ marginTop: 44, fontFamily: SANS, fontWeight: 700, fontSize: 40, color: C.muted }}><Marked text={reel.outro.sub} /></div>
    </div>
  );
};

const voiceExists = (lang: string, text: string) => (manifest as Record<string, number>)[voiceKey(lang, text)] !== undefined;

/** The whole reel: what is on screen at each beat of the narration. */
export const InfoReelView: React.FC<{ video: InfoReel; hook?: number }> = ({ video: reel, hook = 0 }) => {
  const f = useCurrentFrame();
  const { fps, durationInFrames } = useVideoConfig();
  const { beats } = beatsOf(reel, hook);
  const now = [...beats].reverse().find((b) => f >= b.at) ?? beats[0];
  const startOf = (pred: (b: Beat) => boolean) => beats.find(pred)?.at ?? 0;
  let body: React.ReactNode;
  if (now.part === 'intro') {
    body = <Intro reel={reel} promise={reel.hooks[hook] ?? reel.hooks[0]} step={now.step} since={f - startOf((b) => b.part === 'intro' && b.step === 1)} />;
  } else if (now.part === 'chapter') {
    const chapter = reel.chapters[now.chapter];
    const since = (step: number) => f - startOf((b) => b.part === 'chapter' && b.chapter === now.chapter && b.step === step);
    body = <><Heading chapter={chapter} /><Body chapter={chapter} upTo={now.step} since={since} /></>;
  } else {
    body = <Outro reel={reel} since={f - now.at} />;
  }
  return (
    <LangContext.Provider value={reel.lang}>
      <AbsoluteFill>
        <Background />
        <Header series={reel.series} progress={f / durationInFrames} />
        {body}
        {/* the bed sits well under the voice, and fades over the last second */}
        <Audio src={staticFile('audio/pulse.wav')} volume={(fr) => interpolate(fr, [0, durationInFrames - fps, durationInFrames], [0.12, 0.12, 0], { extrapolateRight: 'clamp' })} />
        {beats.map((b, i) => (
          <Sequence key={i} from={b.at} durationInFrames={b.frames + fps} layout="none">
            {voiceExists(reel.lang, b.vo) && <Audio src={staticFile(`voice/${voiceKey(reel.lang, b.vo)}.mp3`)} />}
            {i > 0 && <Audio src={staticFile('audio/pop.wav')} volume={0.25} />}
          </Sequence>
        ))}
      </AbsoluteFill>
    </LangContext.Provider>
  );
};
