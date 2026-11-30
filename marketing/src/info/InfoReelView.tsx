import React, { useContext } from 'react';
import { AbsoluteFill, Audio, Img, interpolate, Sequence, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import '../fonts';
import { ratioOf, shotSrc } from '../components/ScreenRecording';
import { enter, progress } from '../components/motion';
import { LangContext, useNumber } from '../lang';
import { SAFE, WIDTH } from '../theme';
import { beatsOf, type Beat, stripMarks, voiceKey } from './timeline';
import manifest from './voice-manifest.json';
import type { Chapter, InfoReel, Item, Step } from './types';

// "In the app", the owner's pick (docs/marketing/video-engine.md §12): the real screen fills the
// frame and dims, the row the line is about lights up, and its number lifts out of the app on a
// card with a line back to where it sits. Progress is a barbell that gets a plate for every part.
// The pace is the reference's (something new every beat, a payoff per part, visible progress,
// sound); the look is the app's own: its screens, its orange, its font.
const SANS = 'Montserrat, sans-serif';
const ORANGE = '#FF6B3E';
const SHADOW = '0 4px 18px rgba(0,0,0,0.85), 0 2px 4px rgba(0,0,0,0.9)';
const DIM = 0.36; // how far the screen dims around the row that matters

/** "{y:24 g} Protein": a marked word in orange; Montserrat's weight carries the rest. */
const Marked: React.FC<{ text: string }> = ({ text }) => (
  <>{text.split(/(\{[ygrb]:[^}]*\})/g).filter(Boolean).map((p, i) => {
    const m = p.match(/^\{([ygrb]):(.*)\}$/);
    return m ? <span key={i} style={{ color: { y: '#FFB199', g: '#7CF0A6', r: '#FF8A8A', b: '#8FD3FF' }[m[1] as 'y'] }}>{m[2]}</span> : <span key={i}>{p}</span>;
  })}</>
);

type Shot = Extract<Item, { kind: 'screen' }>;
const isDesk = (s: Shot) => s.shot.startsWith('console-desktop');

/** The screen behind a step: its own, else the nearest in its chapter (earlier first). `from` is whose. */
function screenAt(chapter: Chapter, step: number) {
  const own = (i: number): Shot | undefined => {
    const s = chapter.steps[i];
    return s.item?.kind === 'screen' ? s.item : s.screen ? { kind: 'screen', ...s.screen } : undefined;
  };
  for (let i = step; i >= 0; i--) { const sc = own(i); if (sc) return { shot: sc, from: i }; }
  for (let i = step + 1; i < chapter.steps.length; i++) { const sc = own(i); if (sc) return { shot: sc, from: i }; }
  return undefined;
}

/** The number that lifts out of the app for a step on its own screen, or null. */
function popOf(step: Step): { value: string; label: string } | null {
  const it = step.item;
  if (!it || it.kind === 'screen') return null;
  if (it.kind === 'stat') return { value: it.value, label: it.label };
  if (it.kind === 'exercise') return { value: it.dose, label: /^Woche/.test(it.muscle) ? `${it.muscle} · kg × Wdh.` : 'Sätze × Wdh.' };
  if (it.says) { const m = it.says.match(/^([\d.,]+\s*\w+)\s+(.*)$/); return m ? { value: m[1], label: m[2] } : { value: it.says, label: '' }; }
  return null;
}

/** The line a step puts under the screen (a punchline is drawn bigger, as the part's payoff). */
function lineOf(step: Step, fmt: (n: number, d?: number) => string): string | null {
  if (step.callout) return step.callout;
  if (step.line) return step.line;
  const it = step.item;
  if (!it || it.kind === 'screen') return null;
  if (it.kind === 'stat') return it.label;
  if (it.kind === 'exercise') return it.name;
  return `${it.name}, ${fmt(it.grams)} g · ${fmt(it.kcal)} kcal`;
}

// ── the stage: the app, dimmed, with one row lit ───────────────────────────────────────────

const Stage: React.FC<{ shot: Shot; since: number; lit: number }> = ({ shot, since, lit }) => {
  // the screen is always dimmed (words sit on it); `lit` is how far the row that matters is lit
  const lang = useContext(LangContext);
  const src = `${lang}/${shot.shot}`;
  const z = 1.06 + 0.05 * progress(since, 0, 240); // a slow push-in, so the frame is never still
  const w = WIDTH * z, h = w * ratioOf(src), left = -(w - WIDTH) / 2;
  const f = shot.focus;
  const mid = (f.y + f.h / 2) * h;
  const target = Math.max(0, Math.min(Math.max(0, h - 1920), mid - 1920 * 0.4));
  const y = target * progress(since, 0, 16);
  const pad = 10, top = f.y * h - pad, bottom = h - (f.y + f.h) * h - pad, l = f.x * w - pad, r = w - (f.x + f.w) * w - pad;
  return (
    <AbsoluteFill style={{ background: '#111', overflow: 'hidden' }}>
      <div style={{ position: 'absolute', left, top: -y, width: w, height: h }}>
        <Img src={shotSrc(src)} style={{ position: 'absolute', inset: 0, width: w, height: h, filter: `brightness(${DIM})` }} />
        <Img src={shotSrc(src)} style={{ position: 'absolute', inset: 0, width: w, height: h, clipPath: `inset(${top}px ${r}px ${bottom}px ${l}px round 18px)`, opacity: lit }} />
        <div style={{ position: 'absolute', left: l, top, width: w - l - r, height: h - top - bottom, borderRadius: 18, opacity: lit,
          boxShadow: `0 0 0 5px #fff, 0 0 40px 10px rgba(255,107,62,0.65)` }} />
      </div>
    </AbsoluteFill>
  );
};

/** Where the lit row is on screen, for the card and its connector. */
function litRect(shot: Shot, lang: string, since: number) {
  const z = 1.06 + 0.05 * progress(since, 0, 240);
  const w = WIDTH * z, h = w * ratioOf(`${lang}/${shot.shot}`), left = -(w - WIDTH) / 2;
  const f = shot.focus, mid = (f.y + f.h / 2) * h;
  const y = Math.max(0, Math.min(Math.max(0, h - 1920), mid - 1920 * 0.4)) * progress(since, 0, 16);
  return { x: left + f.x * w, y: f.y * h - y, w: f.w * w, h: f.h * h };
}

/** The desktop console in a browser window on a dark desk, zooming in on what matters. */
const Browser: React.FC<{ shot: Shot; since: number }> = ({ shot, since }) => {
  const lang = useContext(LangContext);
  const src = `${lang}/${shot.shot}`;
  const pct = (v: number) => `${v * 100}%`;
  const zoom = 1 + (Math.min(1.9, 0.75 / shot.focus.w) - 1) * interpolate(since, [20, 56], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });
  return (
    <AbsoluteFill style={{ background: 'radial-gradient(ellipse at 50% 40%, #2a2a2a, #121212 75%)', justifyContent: 'center', padding: '0 40px' }}>
      <div style={{ marginTop: -260, borderRadius: 18, overflow: 'hidden', background: '#2a2a2c', boxShadow: '0 20px 60px rgba(0,0,0,0.6)' }}>
        <div style={{ height: 60, display: 'flex', alignItems: 'center', gap: 12, padding: '0 20px' }}>
          {['#ff5f57', '#febc2e', '#28c840'].map((c) => <div key={c} style={{ width: 15, height: 15, borderRadius: 8, background: c }} />)}
          <div style={{ flex: 1, marginLeft: 14, height: 38, borderRadius: 19, background: '#1a1a1c', display: 'flex', alignItems: 'center', padding: '0 20px', fontFamily: SANS, fontWeight: 600, fontSize: 23, color: '#d8d8d8' }}>app.forgeform.de</div>
        </div>
        <div style={{ width: '100%', aspectRatio: `1 / ${ratioOf(src)}`, overflow: 'hidden', position: 'relative', background: '#fff' }}>
          <div style={{ position: 'absolute', inset: 0, transform: `scale(${zoom})`, transformOrigin: `${pct(shot.focus.x + shot.focus.w / 2)} ${pct(shot.focus.y + shot.focus.h / 2)}` }}>
            <Img src={shotSrc(src)} style={{ width: '100%', height: '100%', display: 'block' }} />
          </div>
        </div>
      </div>
    </AbsoluteFill>
  );
};

// ── what sits over the app ─────────────────────────────────────────────────────────────────

const POP_H = 250;
/** Where the pop-out card's top edge sits for a row: above it when the row is low, else below. */
const popTop = (row: { y: number; h: number }) => row.y > 620 ? Math.max(330, row.y - POP_H - 110) : Math.min(1180 - POP_H, row.y + row.h + 110);

/** About how wide the card's text makes it (Montserrat Bold, measured: 88 px a character at 150 px,
 *  60 at 120, 23.5 for the 42 px label), plus its padding. */
const popWidth = (pop: { value: string; label: string }) =>
  Math.max(pop.value.length * (pop.value.length > 6 ? 60 : 88), pop.label.length * 23.5) + 72;

/** The number lifting out of the app: a white card ringed in orange, with a dashed line back to its row. */
const Pop: React.FC<{ pop: { value: string; label: string }; row: { x: number; y: number; w: number; h: number }; t: number }> = ({ pop, row, t }) => {
  const cardW = 470, cardH = POP_H;
  const above = row.y > 620;
  // the card grows with its text (nowrap), so a long label is pulled left far enough to stay in frame
  const cx = Math.min(WIDTH - 60 - cardW - (pop.value.length > 6 ? 140 : 0), WIDTH - 40 - popWidth(pop), Math.max(SAFE.left, row.x + row.w - cardW - 30));
  const cy = popTop(row);
  const ax = row.x + row.w - 50, ay = above ? row.y - 8 : row.y + row.h + 8; // the row end the line points at
  const bx = cx + cardW * 0.7, by = above ? cy + cardH : cy;
  return (
    <>
      <svg style={{ position: 'absolute', inset: 0 }} width={WIDTH} height={1920}>
        <path d={`M ${bx} ${by} C ${bx + 60} ${(by + ay) / 2}, ${ax + 60} ${(by + ay) / 2}, ${ax} ${ay}`} stroke={ORANGE} strokeWidth={7} fill="none"
          strokeDasharray={`16 12`} style={{ clipPath: `inset(0 ${100 - Math.min(1, t * 1.4) * 100}% 0 0)` }} opacity={Math.min(1, t * 2)} />
        <circle cx={ax} cy={ay} r={10 * Math.min(1, t * 2)} fill={ORANGE} />
      </svg>
      <div style={{ position: 'absolute', left: cx, top: cy, minWidth: cardW - 80, minHeight: cardH, boxSizing: 'border-box', whiteSpace: 'nowrap', background: '#fff', borderRadius: 28, padding: '18px 36px',
        boxShadow: `0 0 0 9px ${ORANGE}, 0 26px 60px rgba(0,0,0,0.6)`, transform: `rotate(-3deg) scale(${0.2 + 0.8 * t})`, transformOrigin: `${(ax - cx) / cardW * 100}% ${above ? 100 : 0}%`, opacity: Math.min(1, t * 3) }}>
        <div style={{ fontFamily: SANS, fontWeight: 700, fontSize: pop.value.length > 6 ? 120 : 150, lineHeight: 1.02, color: '#111', letterSpacing: -2 }}>{pop.value}</div>
        {pop.label && <div style={{ fontFamily: SANS, fontWeight: 700, fontSize: 42, color: ORANGE }}>{pop.label}</div>}
      </div>
    </>
  );
};

/** The part, as the app would show a set: an orange circle with its number, and what it is. */
const Chip: React.FC<{ reel: InfoReel; at: number; t: number }> = ({ reel, at, t }) => {
  const chapter = reel.chapters[at];
  const n = chapter.heading.match(/\d+/)?.[0];
  const word = n ? chapter.heading.replace(/[#\s]*\d+.*$/, '').trim() : 'Teil';
  return (
    <div style={{ position: 'absolute', top: SAFE.top, left: SAFE.left, right: SAFE.right, display: 'flex', alignItems: 'center', gap: 20,
      transform: `translateX(${(1 - t) * -120}px)`, opacity: Math.min(1, t * 2) }}>
      <div style={{ width: 112, height: 112, borderRadius: 56, background: ORANGE, color: '#fff', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center',
        fontFamily: SANS, fontWeight: 700, lineHeight: 1, boxShadow: '0 8px 24px rgba(0,0,0,0.5)', flexShrink: 0 }}>
        <span style={{ fontSize: word.length > 8 ? 17 : 22 }}>{word}</span><span style={{ fontSize: 50 }}>{n ?? at + 1}</span>
      </div>
      <div style={{ fontFamily: SANS, fontWeight: 700, color: '#fff', textShadow: SHADOW }}>
        <div style={{ fontSize: 30, opacity: 0.85 }}>von {reel.chapters.length}</div>
        <div style={{ fontSize: 58, lineHeight: 1.05 }}>{chapter.tag ?? chapter.heading}</div>
      </div>
    </div>
  );
};

/** The lesson's line under the app; a punchline sits on an orange slab. */
const CAPTION_TOP = 1190;
const Caption: React.FC<{ text: string; punch: boolean; t: number; top?: number; bottom?: number }> = ({ text, punch, t, top = CAPTION_TOP, bottom }) => (
  <div style={{ position: 'absolute', ...(bottom === undefined ? { top } : { bottom: 1920 - bottom }), left: SAFE.left, right: SAFE.right - 30, transform: `translateY(${(1 - t) * 40}px)`, opacity: Math.min(1, t * 2.5) }}>
    {punch ? (
      <span style={{ display: 'inline', fontFamily: SANS, fontWeight: 700, fontSize: 76, lineHeight: 1.35, color: '#fff', background: ORANGE, padding: '6px 22px', borderRadius: 16,
        boxDecorationBreak: 'clone', WebkitBoxDecorationBreak: 'clone', boxShadow: '0 12px 30px rgba(0,0,0,0.5)' }}>{stripMarks(text)}</span>
    ) : (
      // on a dark backing: the line can land on the lit (bright) part of the screen
      <span style={{ display: 'inline', fontFamily: SANS, fontWeight: 700, fontSize: 62, lineHeight: 1.42, color: '#fff', background: 'rgba(18,18,18,0.86)', padding: '6px 20px',
        borderRadius: 14, boxDecorationBreak: 'clone', WebkitBoxDecorationBreak: 'clone' }}><Marked text={text} /></span>
    )}
  </div>
);

/** Progress as a barbell: a plate for every part, the newest sliding on from the outside. */
const Barbell: React.FC<{ n: number; loaded: number; t: number }> = ({ n, loaded, t }) => {
  const plate = 30, gap = 6, inner = 330;
  const plates = (side: -1 | 1) => Array.from({ length: n }, (_, k) => {
    const on = k < loaded;
    const fresh = k === loaded - 1;
    const slide = fresh ? (1 - t) * 260 : 0;
    const x = side < 0 ? inner - (k + 1) * (plate + gap) - slide : 900 - inner + k * (plate + gap) + slide;
    return <rect key={`${side}${k}`} x={x} y={10} width={plate} height={130} rx={8} fill={on ? ORANGE : 'rgba(255,255,255,0.18)'} />;
  });
  return (
    <svg style={{ position: 'absolute', top: 1400, left: (WIDTH - 900) / 2, filter: 'drop-shadow(0 8px 16px rgba(0,0,0,0.6))' }} width={900} height={150} viewBox="0 0 900 150">
      <rect x={0} y={67} width={900} height={16} rx={8} fill="#cfcfcf" />
      <rect x={inner} y={50} width={14} height={50} rx={4} fill="#9e9e9e" /><rect x={900 - inner - 14} y={50} width={14} height={50} rx={4} fill="#9e9e9e" />
      {plates(-1)}{plates(1)}
    </svg>
  );
};

/** A big line on a dimmed screen: the opening and the closing. */
const Title: React.FC<{ title: string; sub?: string; t: number; top: number }> = ({ title, sub, t, top }) => (
  <div style={{ position: 'absolute', top, left: SAFE.left, right: SAFE.right - 30, transform: `scale(${1.15 - 0.15 * t})`, transformOrigin: 'left top', opacity: Math.min(1, t * 2) }}>
    <div style={{ fontFamily: SANS, fontWeight: 700, fontSize: 104, lineHeight: 1.05, color: '#fff', textShadow: SHADOW, letterSpacing: -1 }}><Marked text={title} /></div>
    {sub && <div style={{ marginTop: 22, fontFamily: SANS, fontWeight: 700, fontSize: 52, color: ORANGE, textShadow: SHADOW }}>{sub}</div>}
  </div>
);

// ── the problem a silent reel opens on ────────────────────────────────────────────────────

const rnd = (i: number, n: number) => ((Math.sin(i * 127.1 + n * 311.7) * 43758.5453) % 1 + 1) % 1;

/**
 * The coach's mess, piling up under the hook: messages, files and forms as plain notification
 * cards (no messenger's or spreadsheet's look; it is nobody's screen), one every few frames,
 * with a count that keeps climbing. On the turn they fall away.
 */
const Pain: React.FC<{ hook: string; items: string[]; f: number; turn: string | null; turnSince: number }> = ({ hook, items, f, turn, turnSince }) => {
  const shown = Math.min(items.length, Math.floor(f / 9) + 1);
  const fall = turn ? progress(turnSince, 0, 12) : 0;
  const jitter = turn ? 0 : Math.sin(f * 1.7) * Math.min(6, shown * 0.9);
  return (
    <AbsoluteFill style={{ background: 'radial-gradient(ellipse at 50% 35%, #2b2b2b 0%, #141414 75%)', overflow: 'hidden' }}>
      <div style={{ position: 'absolute', top: SAFE.top + 10, left: SAFE.left, right: SAFE.right - 20, fontFamily: SANS, fontWeight: 700, fontSize: 84, lineHeight: 1.1,
        color: '#fff', textShadow: SHADOW, opacity: 1 - fall, transform: `scale(${1.12 - 0.12 * enter(f, 0, 14)})`, transformOrigin: 'left top' }}><Marked text={hook} /></div>
      <div style={{ position: 'absolute', top: 470, right: SAFE.right - 10, width: 96, height: 96, borderRadius: 48, background: '#E53935', color: '#fff', fontFamily: SANS, fontWeight: 700,
        fontSize: 44, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 8px 20px rgba(0,0,0,0.5)', transform: `scale(${1 + 0.15 * Math.max(0, 1 - (f % 9) / 6)})`,
        opacity: 1 - fall }}>{shown * 3 + 2}</div>
      {items.slice(0, shown).map((text, i) => {
        const t = enter(f - i * 9, 0, 12);
        const y = 600 + i * 134 - (shown > 6 ? (shown - 6) * 134 : 0);
        const x = SAFE.left - 10 + (rnd(i, 1) - 0.5) * 80;
        const rot = (rnd(i, 2) - 0.5) * 7;
        const initial = text.match(/·\s*(\p{Lu})/u)?.[1] ?? text.match(/\p{L}/u)?.[0]?.toUpperCase() ?? '·';
        return (
          <div key={i} style={{ position: 'absolute', left: x + jitter * (i % 2 ? 1 : -1), top: y + fall * (900 + i * 60), width: 900, display: 'flex', alignItems: 'center', gap: 22,
            background: '#f4f4f4', borderRadius: 26, padding: '20px 26px', boxShadow: '0 14px 34px rgba(0,0,0,0.55)',
            transform: `rotate(${rot + fall * (i % 2 ? 25 : -25)}deg) scale(${0.7 + 0.3 * t})`, opacity: Math.min(1, t * 2) }}>
            <div style={{ width: 62, height: 62, borderRadius: 31, background: '#9e9e9e', color: '#fff', fontFamily: SANS, fontWeight: 700, fontSize: 30,
              display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>{initial}</div>
            <div style={{ fontFamily: SANS, fontWeight: 600, fontSize: 42, color: '#222', lineHeight: 1.2 }}>{text}</div>
          </div>
        );
      })}
      {turn && (
        <div style={{ position: 'absolute', top: 820, left: 0, right: 0, textAlign: 'center' }}>
          <span style={{ display: 'inline-block', fontFamily: SANS, fontWeight: 700, fontSize: 110, color: '#fff', background: ORANGE, padding: '10px 44px', borderRadius: 24,
            transform: `scale(${1.5 - 0.5 * enter(turnSince, 0, 12)}) rotate(-2deg)`, boxShadow: '0 20px 50px rgba(0,0,0,0.6)' }}>{turn}</span>
        </div>
      )}
    </AbsoluteFill>
  );
};

const firstShot = (reel: InfoReel) => {
  for (const c of reel.chapters) { const s = screenAt(c, 0); if (s && !isDesk(s.shot)) return s.shot; }
  return undefined;
};
const lastShot = (reel: InfoReel) => {
  for (let i = reel.chapters.length - 1; i >= 0; i--) { const c = reel.chapters[i]; const s = screenAt(c, c.steps.length - 1); if (s && !isDesk(s.shot)) return s.shot; }
  return undefined;
};

const voiceExists = (lang: string, text: string) => (manifest as Record<string, number>)[voiceKey(lang, text)] !== undefined;

export const InfoReelView: React.FC<{ video: InfoReel; hook?: number }> = ({ video: reel, hook = 0 }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const fmt = useNumber();
  const { beats } = beatsOf(reel, hook);
  const now = [...beats].reverse().find((b) => f >= b.at) ?? beats[0];
  const since = f - now.at;
  const startOf = (pred: (b: Beat) => boolean) => beats.find(pred)?.at ?? 0;
  const n = reel.chapters.length;

  let view: React.ReactNode;
  if (now.part === 'chapter') {
    const chapter = reel.chapters[now.chapter];
    const step = chapter.steps[now.step];
    const shown = screenAt(chapter, now.step)!;
    const screenSince = f - startOf((b) => b.part === 'chapter' && b.chapter === now.chapter && b.step === shown.from);
    const chapterSince = f - startOf((b) => b.part === 'chapter' && b.chapter === now.chapter && b.step === 0);
    const ownScreen = shown.from === now.step;
    const pop = ownScreen ? popOf(step) : null;
    const line = reel.silent ? step.callout ?? step.line ?? step.vo : lineOf(step, fmt);
    const desk = isDesk(shown.shot);
    // the row lights while its own step speaks, and goes out for a line spoken over a borrowed screen
    const lit = desk ? 0 : ownScreen ? progress(screenSince, 8, 18) : 1 - progress(since, 0, 10);
    // a single row near the end of a capture can't scroll up past the image's end, so it can land
    // where the caption sits: its caption then goes under the row, or, with no room there before the
    // platform's bottom bar, above the row's card (a tall region keeps the usual place)
    const row = desk ? null : litRect(shown.shot, reel.lang, screenSince);
    const clash = !!row && ownScreen && row.h < 250 && row.y + row.h > CAPTION_TOP - 20 && row.y < CAPTION_TOP + 200;
    const below = clash && row!.y + row!.h + 36 + 200 < 1920 - SAFE.bottom;
    const captionAt = !clash ? {} : below ? { top: row!.y + row!.h + 36 } : { bottom: (pop ? popTop(row!) : row!.y) - 36 };
    view = (
      <>
        {desk ? <Browser shot={shown.shot} since={screenSince} /> : <Stage shot={shown.shot} since={screenSince} lit={lit} />}
        {pop && !desk && <Pop pop={pop} row={litRect(shown.shot, reel.lang, screenSince)} t={enter(since, 14, 13)} />}
        {!reel.silent && <Chip reel={reel} at={now.chapter} t={enter(chapterSince, 0, 14)} />}
        {line && <Caption text={line} punch={!!step.callout} t={enter(since, pop ? 22 : 4, 14)} {...captionAt} />}
        {desk && !line && <Caption text="Geht auch am Rechner, im Browser" punch={false} t={enter(since, 4, 14)} />}
        {!reel.silent && <Barbell n={n} loaded={now.chapter + 1} t={progress(chapterSince, 0, 12)} />}
      </>
    );
  } else if (now.part === 'intro' && reel.silent && reel.pain) {
    const turnAt = startOf((b) => b.part === 'intro' && b.step === 1);
    view = <Pain hook={reel.hooks[hook] ?? reel.hooks[0]} items={reel.pain} f={Math.min(f, turnAt)} turn={now.step === 1 ? reel.intro.vo : null} turnSince={f - turnAt} />;
  } else {
    const intro = now.part === 'intro';
    const shot = intro ? firstShot(reel) : lastShot(reel);
    view = (
      <>
        {shot && <Stage shot={shot} since={f} lit={0} />}
        <AbsoluteFill style={{ background: 'linear-gradient(180deg, rgba(0,0,0,0.55), rgba(0,0,0,0.25) 50%, rgba(0,0,0,0.55))' }} />
        {intro ? (
          <>
            <Title title={reel.intro.title} sub={reel.intro.tag} t={enter(f, 0, 14)} top={360} />
            {now.step === 1 && <Caption text={reel.hooks[hook] ?? reel.hooks[0]} punch t={enter(since, 0, 13)} />}
            <Barbell n={n} loaded={0} t={1} />
          </>
        ) : (
          <>
            <Title title={reel.outro.ask} sub={reel.outro.keyword ? `Kommentier „${reel.outro.keyword}“` : undefined} t={enter(since, 0, 14)} top={420} />
            {!reel.silent && <Barbell n={n} loaded={n} t={1} />}
          </>
        )}
      </>
    );
  }
  return (
    <LangContext.Provider value={reel.lang}>
      <AbsoluteFill>
        {view}
        {/* no music: the sound is chosen at upload from the platform's own library (§14) */}
        {beats.map((b, i) => {
          const opens = b.part === 'chapter' && b.step === 0;
          const step = b.part === 'chapter' ? reel.chapters[b.chapter].steps[b.step] : undefined;
          const sfx = opens ? (reel.silent ? 'whoosh' : 'clank') : b.part === 'outro' ? 'whoosh' : step?.callout ? 'ding' : step && (reel.silent || popOf(step) || step.line) ? 'pop' : reel.silent && b.part === 'intro' && b.step === 1 ? 'clank' : undefined;
          return (
            <Sequence key={i} from={b.at} durationInFrames={b.frames + fps} layout="none">
              {!reel.silent && voiceExists(reel.lang, b.vo) && <Audio src={staticFile(`voice/${voiceKey(reel.lang, b.vo)}.mp3`)} />}
              {i > 0 && sfx && <Audio src={staticFile(`audio/${sfx}.wav`)} volume={sfx === 'clank' ? 0.45 : sfx === 'whoosh' ? 0.4 : 0.3} />}
            </Sequence>
          );
        })}
      </AbsoluteFill>
    </LangContext.Provider>
  );
};
