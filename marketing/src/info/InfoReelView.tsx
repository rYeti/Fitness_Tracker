import React, { useContext } from 'react';
import { AbsoluteFill, Audio, Img, interpolate, Sequence, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import '../fonts';
import { ratioOf, shotSrc } from '../components/ScreenRecording';
import { enter } from '../components/motion';
import { LangContext, useNumber } from '../lang';
import { SAFE, WIDTH } from '../theme';
import { beatsOf, type Beat, voiceKey } from './timeline';
import manifest from './voice-manifest.json';
import type { Chapter, InfoReel, Item, Step } from './types';

// What makes an info reel hold attention (docs/marketing/video-engine.md §11), taken from the
// owner's reference and carried over to fitness and to the app: a saturated background that never
// stops moving, the thing itself shown big from the first frame (here: real app screens as cards),
// a header that names the part and its key fact in a yellow pill, cards added one by one with a
// line between them, coloured keywords, a punchline badge that pops, a swish between parts and
// dashes that count them. No card-game art and no circle: rays, rising particles, the app.
export const HANDLE = '@forgeform'; // placeholder: the account's real handle once it exists
const ANTON = 'Anton, sans-serif';
const INTER = 'Inter, sans-serif';
const Y = '#FFD60A';
const MARK = { y: Y, g: '#4ADE80', r: '#FF5A5F', b: '#5BC0FF' } as const;
const SHADOW = '0 4px 0 rgba(0,0,0,0.55), 0 0 18px rgba(0,0,0,0.45)';
const W = WIDTH - SAFE.left - SAFE.right;

/** Background per series: saturated, as the reference is, and in the subject's colour. */
const palette = (reel: InfoReel) =>
  reel.audience === 'trainers' ? ['#07122e', '#16357a'] // coaches: deep blue
  : /Krafttraining|Trainingspläne/.test(reel.series) ? ['#24060a', '#7a1420'] // training: deep red
  : ['#03231b', '#0b6248']; // food and the app: deep green

const Marked: React.FC<{ text: string }> = ({ text }) => (
  <>{text.split(/(\{[ygrb]:[^}]*\})/g).filter(Boolean).map((p, i) => {
    const m = p.match(/^\{([ygrb]):(.*)\}$/);
    return m ? <span key={i} style={{ color: MARK[m[1] as keyof typeof MARK] }}>{m[2]}</span> : <span key={i}>{p}</span>;
  })}</>
);

// ── the moving background ──────────────────────────────────────────────────────────────────

const PARTICLES = Array.from({ length: 34 }, (_, i) => {
  const r = (n: number) => ((Math.sin(i * 127.1 + n * 311.7) * 43758.5453) % 1 + 1) % 1;
  return { x: r(1) * WIDTH, y: r(2) * 1920, size: 4 + r(3) * 10, speed: 0.6 + r(4) * 1.8, alpha: 0.12 + r(5) * 0.3 };
});

const Background: React.FC<{ reel: InfoReel; f: number }> = ({ reel, f }) => {
  const [deep, bright] = palette(reel);
  return (
    <AbsoluteFill style={{ background: `linear-gradient(180deg, ${deep} 0%, ${bright} 48%, ${deep} 100%)`, overflow: 'hidden' }}>
      {/* light rays fanning down from above the frame, turning slowly */}
      <div style={{ position: 'absolute', left: -600, right: -600, top: -900, height: 2600, opacity: 0.22,
        background: `repeating-conic-gradient(from ${f * 0.08}deg at 50% 0%, rgba(255,255,255,0.55) 0deg 3deg, transparent 3deg 14deg)`,
        maskImage: 'linear-gradient(180deg, black 30%, transparent 85%)', WebkitMaskImage: 'linear-gradient(180deg, black 30%, transparent 85%)' }} />
      {PARTICLES.map((p, i) => (
        <div key={i} style={{ position: 'absolute', left: p.x + Math.sin((f + i * 20) / 40) * 18, top: ((p.y - f * p.speed) % 1920 + 1920) % 1920,
          width: p.size, height: p.size, borderRadius: p.size, background: i % 4 ? '#fff' : Y, opacity: p.alpha, filter: 'blur(1px)' }} />
      ))}
    </AbsoluteFill>
  );
};

// ── cards: real app screens ────────────────────────────────────────────────────────────────

type Shot = Extract<Item, { kind: 'screen' }>;
const isDesk = (s: Shot) => s.shot.startsWith('console-desktop');
const CARD_K = 1.25; // a phone card is a portrait window of the screen, centred on what matters

/** A window of a real app screen, as a card: the phone screen around the focus, or the console in a browser. */
const Card: React.FC<{ shot: Shot; w: number; glow?: number }> = ({ shot, w, glow = 0 }) => {
  const lang = useContext(LangContext);
  const src = `${lang}/${shot.shot}`;
  const r = ratioOf(src);
  const imgH = w * r;
  const desk = isDesk(shot);
  const h = desk ? imgH : w * CARD_K;
  const mid = (shot.focus.y + shot.focus.h / 2) * imgH;
  const top = desk ? 0 : Math.max(0, Math.min(imgH - h, mid - h / 2));
  return (
    <div style={{ width: w, borderRadius: 18, overflow: 'hidden', background: '#2a2a2c', border: '5px solid #fff',
      boxShadow: `0 18px 40px rgba(0,0,0,0.5), 0 0 ${60 * glow}px ${16 * glow}px rgba(255,214,10,${0.75 * glow})` }}>
      {desk && (
        <div style={{ height: 34, display: 'flex', alignItems: 'center', gap: 8, padding: '0 12px', background: '#2a2a2c' }}>
          {['#ff5f57', '#febc2e', '#28c840'].map((c) => <div key={c} style={{ width: 11, height: 11, borderRadius: 6, background: c }} />)}
          <div style={{ marginLeft: 10, fontFamily: INTER, fontWeight: 600, fontSize: 17, color: '#cfcfcf' }}>app.forgeform.de</div>
        </div>
      )}
      <div style={{ width: w, height: h, position: 'relative', overflow: 'hidden', background: '#fff' }}>
        <Img src={shotSrc(src)} style={{ position: 'absolute', left: 0, top: -top, width: w, height: imgH }} />
      </div>
    </div>
  );
};

/** The screens a chapter has shown so far, each once, in order: its row of cards. */
function cardsUpTo(chapter: Chapter, step: number) {
  const out: { shot: Shot; step: number }[] = [];
  chapter.steps.slice(0, step + 1).forEach((s, i) => {
    const shot: Shot | undefined = s.item?.kind === 'screen' ? s.item : s.screen ? { kind: 'screen', ...s.screen } : undefined;
    if (shot && !out.some((c) => c.shot.shot === shot.shot && c.shot.focus === shot.focus)) out.push({ shot, step: i });
  });
  return out;
}

const cardWidth = (cards: { shot: Shot }[]) => {
  if (cards.some((c) => isDesk(c.shot))) return cards.length === 1 ? 900 : 430;
  return [0, 640, 460, 300, 228][Math.min(4, cards.length)];
};

/** The row: cards side by side with a yellow line between them; the newest flies in from big. */
const CardRow: React.FC<{ cards: { shot: Shot; step: number }[]; since: (step: number) => number; top: number }> = ({ cards, since, top }) => {
  const w = cardWidth(cards);
  return (
    <div style={{ position: 'absolute', top, left: 0, right: 0, display: 'flex', justifyContent: 'center', alignItems: 'center' }}>
      {cards.map((c, i) => {
        const t = enter(since(c.step), 0, 14);
        return (
          <React.Fragment key={i}>
            {i > 0 && <div style={{ width: 40 * Math.min(1, t * 1.5), height: 8, background: Y, borderRadius: 4, boxShadow: '0 0 12px rgba(255,214,10,0.8)' }} />}
            <div style={{ transform: `translateY(${(1 - t) * 260}px) scale(${1.45 - 0.45 * t}) rotate(${(1 - t) * -6}deg)`, opacity: Math.min(1, t * 3), zIndex: i === cards.length - 1 ? 2 : 1 }}>
              <Card shot={c.shot} w={w} glow={Math.max(0, 1 - since(c.step) / 30)} />
            </div>
          </React.Fragment>
        );
      })}
    </div>
  );
};

const rowHeight = (cards: { shot: Shot }[], lang: string) => {
  if (!cards.length) return 0;
  const w = cardWidth(cards);
  return Math.max(...cards.map((c) => (isDesk(c.shot) ? w * ratioOf(`${lang}/${c.shot.shot}`) + 34 : w * CARD_K))) + 10;
};

// ── text ───────────────────────────────────────────────────────────────────────────────────

/** What a step writes under the cards, or null (a screen alone says it with the voice). */
function lineOf(step: Step, fmt: (n: number, d?: number) => string): string | null {
  if (step.line) return step.line;
  const it = step.item;
  if (!it || it.kind === 'screen') return null;
  if (it.kind === 'stat') return `${it.label}: {y:${it.value}}`;
  if (it.kind === 'exercise') return `${it.name}: {y:${it.dose}}`;
  return `${it.name}, ${fmt(it.grams)} g: {y:${fmt(it.kcal)} kcal}${it.says ? ` · {g:${it.says}}` : ''}`;
}

const Header: React.FC<{ reel: InfoReel; chapter: Chapter; t: number }> = ({ reel, chapter, t }) => (
  <div style={{ position: 'absolute', top: SAFE.top - 20, left: SAFE.left, right: SAFE.right }}>
    <div style={{ fontFamily: INTER, fontWeight: 700, fontSize: 26, color: 'rgba(255,255,255,0.75)', letterSpacing: 1 }}>{HANDLE} · <span style={{ color: Y }}>{reel.series}</span></div>
    <div style={{ marginTop: 10, display: 'flex', alignItems: 'center', gap: 18, flexWrap: 'wrap' }}>
      <span style={{ fontFamily: ANTON, fontSize: 84, lineHeight: 1.05, color: '#fff', textTransform: 'uppercase', textShadow: SHADOW }}>{chapter.heading}</span>
      {chapter.tag && (
        <span style={{ fontFamily: ANTON, fontSize: 68, lineHeight: 1.1, color: '#111', background: Y, padding: '2px 22px', borderRadius: 14, textTransform: 'uppercase',
          transform: `scale(${0.6 + 0.4 * t})`, transformOrigin: 'left center', boxShadow: '0 6px 0 rgba(0,0,0,0.35)' }}>{chapter.tag}</span>
      )}
    </div>
  </div>
);

/** A punchline: dark pill with a yellow border, popping in over everything. */
const Badge: React.FC<{ text: string; t: number; top: number }> = ({ text, t, top }) => (
  <div style={{ position: 'absolute', top, left: SAFE.left - 20, right: SAFE.right - 40, textAlign: 'center' }}>
    <span style={{ display: 'inline-block', fontFamily: ANTON, fontSize: 84, lineHeight: 1.15, color: '#fff', textTransform: 'uppercase', background: 'rgba(8,12,30,0.92)',
      border: `6px solid ${Y}`, borderRadius: 22, padding: '10px 34px', transform: `scale(${1.6 - 0.6 * t}) rotate(${(1 - t) * 4 - 1.5}deg)`, opacity: Math.min(1, t * 3),
      boxShadow: '0 12px 30px rgba(0,0,0,0.5)' }}><Marked text={text} /></span>
  </div>
);

const Dashes: React.FC<{ n: number; at: number; top: number }> = ({ n, at, top }) => (
  <div style={{ position: 'absolute', top, left: 0, right: 0, display: 'flex', justifyContent: 'center', gap: 14 }}>
    {Array.from({ length: n }, (_, i) => (
      <div key={i} style={{ width: 70, height: 10, borderRadius: 5, background: i <= at ? Y : 'rgba(255,255,255,0.3)', boxShadow: i <= at ? '0 0 10px rgba(255,214,10,0.7)' : 'none' }} />
    ))}
  </div>
);

/** A swish across the frame as a part begins. */
const Wipe: React.FC<{ since: number }> = ({ since }) => {
  if (since > 12) return null;
  const x = interpolate(since, [0, 12], [-1400, 1400]);
  return (
    <AbsoluteFill style={{ pointerEvents: 'none', overflow: 'hidden' }}>
      <div style={{ position: 'absolute', top: -200, bottom: -200, left: x, width: 700, transform: 'skewX(-18deg)',
        background: `linear-gradient(90deg, transparent, rgba(255,255,255,0.0) 10%, rgba(255,255,255,0.85) 45%, ${Y} 55%, transparent)`, filter: 'blur(8px)', opacity: 0.85 }} />
    </AbsoluteFill>
  );
};

// ── the parts of a reel ────────────────────────────────────────────────────────────────────

/** Every phone screen the reel shows, each once: the intro's fan and the outro's. */
const allScreens = (reel: InfoReel) => {
  const out: Shot[] = [];
  for (const c of reel.chapters) for (const { shot } of cardsUpTo(c, c.steps.length - 1)) if (!out.some((o) => o.shot === shot.shot) && !isDesk(shot)) out.push(shot);
  return out;
};

/** Three cards fanned out, the middle one in front: the reference's opening, with the app. */
const Fan: React.FC<{ reel: InfoReel; since: number; top: number; w: number }> = ({ reel, since, top, w }) => {
  const cards = allScreens(reel).slice(0, 3);
  const order = cards.length === 3 ? [0, 2, 1] : cards.map((_, i) => i); // the middle one drawn last, in front
  return (
    <div style={{ position: 'absolute', top, left: 0, right: 0, height: w * CARD_K + 40 }}>
      {order.map((i) => {
        const side = cards.length === 3 ? i - 1 : i - (cards.length - 1) / 2;
        const t = enter(since, Math.abs(side) * 4, 14);
        return (
          <div key={i} style={{ position: 'absolute', left: WIDTH / 2 - w / 2 + side * w * 0.62 * t, top: Math.abs(side) * 40,
            transform: `rotate(${side * 9 * t}deg) scale(${side === 0 ? 1.05 : 0.9})`, opacity: Math.min(1, t * 2) }}>
            <Card shot={cards[i]} w={w} glow={side === 0 ? 0.6 + 0.4 * Math.sin(since / 10) : 0} />
          </div>
        );
      })}
    </div>
  );
};

const Intro: React.FC<{ reel: InfoReel; promise: string; step: number; since: number; f: number }> = ({ reel, promise, step, since, f }) => {
  const size = Math.min(130, (W + 80) / (reel.intro.title.length * 0.42));
  return (
    <>
      <div style={{ position: 'absolute', top: SAFE.top - 10, left: 0, right: 0, textAlign: 'center' }}>
        <div style={{ fontFamily: ANTON, fontSize: size, lineHeight: 1, color: '#fff', textTransform: 'uppercase', textShadow: SHADOW }}>{reel.intro.title}</div>
        <span style={{ display: 'inline-block', marginTop: 14, fontFamily: ANTON, fontSize: 52, color: '#fff', background: '#E53935', padding: '2px 22px', borderRadius: 10, textTransform: 'uppercase' }}>{reel.intro.tag}</span>
      </div>
      <Fan reel={reel} since={f} top={470} w={420} />
      {step >= 1 && (
        <div style={{ position: 'absolute', top: 1130, left: SAFE.left - 20, right: SAFE.right - 40, textAlign: 'center' }}>
          <span style={{ display: 'inline-block', fontFamily: ANTON, fontSize: 74, lineHeight: 1.15, color: '#fff', textTransform: 'uppercase', background: 'rgba(8,12,30,0.9)',
            border: `6px solid ${Y}`, borderRadius: 20, padding: '8px 30px', transform: `scale(${1.5 - 0.5 * enter(since, 0, 13)})` }}><Marked text={promise} /></span>
        </div>
      )}
    </>
  );
};

const Outro: React.FC<{ reel: InfoReel; since: number; f: number }> = ({ reel, since, f }) => {
  const t = enter(since, 6, 14);
  return (
    <>
      <Fan reel={reel} since={f} top={250} w={260} />
      <div style={{ position: 'absolute', top: 700, left: SAFE.left, right: SAFE.right - 40, textAlign: 'center', fontFamily: ANTON, fontSize: 92, lineHeight: 1.1, color: '#fff',
        textTransform: 'uppercase', textShadow: SHADOW, transform: `scale(${1.3 - 0.3 * enter(since, 0, 14)})` }}><Marked text={reel.outro.ask} /></div>
      {reel.outro.keyword && (
        <div style={{ position: 'absolute', top: 1110, left: 0, right: 0, display: 'flex', justifyContent: 'center', alignItems: 'center', gap: 22,
          opacity: Math.min(1, t * 2), transform: `translateY(${(1 - t) * 50}px)` }}>
          <div style={{ width: 84, height: 84, borderRadius: 42, background: '#3a3a3d', border: '4px solid #fff' }} />
          <div style={{ background: '#fff', borderRadius: 30, borderTopLeftRadius: 6, padding: '14px 34px' }}>
            <div style={{ fontFamily: INTER, fontWeight: 600, fontSize: 26, color: '#777' }}>du · jetzt</div>
            <div style={{ fontFamily: ANTON, fontSize: 80, color: '#111', lineHeight: 1.05, textTransform: 'uppercase' }}>{reel.outro.keyword}</div>
          </div>
        </div>
      )}
    </>
  );
};

/** A chapter so far: header, the row of screens, the lines under it, the punchline, the dashes. */
const Body: React.FC<{ reel: InfoReel; at: number; step: number; since: (step: number) => number }> = ({ reel, at, step, since }) => {
  const lang = useContext(LangContext);
  const fmt = useNumber();
  const chapter = reel.chapters[at];
  const cards = cardsUpTo(chapter, step);
  const rowTop = 420;
  const linesTop = rowTop + rowHeight(cards, lang) + 40;
  const steps = chapter.steps.map((s, i) => ({ s, i })).slice(0, step + 1);
  const callout = steps.find(({ s }) => s.callout);
  return (
    <>
      <Header reel={reel} chapter={chapter} t={enter(since(0), 2, 12)} />
      <CardRow cards={cards} since={since} top={rowTop} />
      <div style={{ position: 'absolute', top: linesTop, left: SAFE.left - 10, right: SAFE.right - 50, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
        {steps.map(({ s, i }) => {
          const text = lineOf(s, fmt);
          const t = enter(since(i), 0, 12);
          return (
            <React.Fragment key={i}>
              {text && <div style={{ fontFamily: ANTON, fontSize: cards.length ? 62 : 80, lineHeight: 1.12, color: '#fff', textAlign: 'center', textTransform: 'uppercase',
                textShadow: SHADOW, transform: `scale(${1.25 - 0.25 * t})`, opacity: Math.min(1, t * 3) }}><Marked text={text} /></div>}
              {s.note && <div style={{ fontFamily: INTER, fontWeight: 600, fontSize: 28, color: 'rgba(255,255,255,0.75)', textAlign: 'center', opacity: t }}>{s.note}</div>}
            </React.Fragment>
          );
        })}
      </div>
      {callout && <Badge text={callout.s.callout!} t={enter(since(callout.i), 0, 11)} top={1340} />}
      <Dashes n={reel.chapters.length} at={at} top={1510} />
    </>
  );
};

const voiceExists = (lang: string, text: string) => (manifest as Record<string, number>)[voiceKey(lang, text)] !== undefined;

export const InfoReelView: React.FC<{ video: InfoReel; hook?: number }> = ({ video: reel, hook = 0 }) => {
  const f = useCurrentFrame();
  const { fps, durationInFrames } = useVideoConfig();
  const { beats } = beatsOf(reel, hook);
  const now = [...beats].reverse().find((b) => f >= b.at) ?? beats[0];
  const startOf = (pred: (b: Beat) => boolean) => beats.find(pred)?.at ?? 0;
  // a punchline lands with a small shake of the whole frame
  const calloutBeat = now.part === 'chapter' && reel.chapters[now.chapter].steps[now.step].callout ? f - now.at : 99;
  const shake = calloutBeat < 10 ? Math.sin(calloutBeat * 2.4) * (10 - calloutBeat) * 1.6 : 0;

  let body: React.ReactNode;
  let partStart = 0;
  if (now.part === 'intro') {
    body = <Intro reel={reel} promise={reel.hooks[hook] ?? reel.hooks[0]} step={now.step} since={f - startOf((b) => b.part === 'intro' && b.step === 1)} f={f} />;
  } else if (now.part === 'chapter') {
    const since = (step: number) => f - startOf((b) => b.part === 'chapter' && b.chapter === now.chapter && b.step === step);
    partStart = startOf((b) => b.part === 'chapter' && b.chapter === now.chapter && b.step === 0);
    body = <Body reel={reel} at={now.chapter} step={now.step} since={since} />;
  } else {
    partStart = now.at;
    body = <Outro reel={reel} since={f - now.at} f={f} />;
  }
  const inPart = f - partStart;
  return (
    <LangContext.Provider value={reel.lang}>
      <AbsoluteFill>
        <Background reel={reel} f={f} />
        <AbsoluteFill style={{ transform: `translate(${shake}px, ${shake * 0.4}px)${now.part !== 'intro' ? ` translateX(${Math.max(0, 1 - inPart / 8) * 80}px)` : ''}` }}>{body}</AbsoluteFill>
        {now.part !== 'intro' && <Wipe since={inPart} />}
        <Audio src={staticFile('audio/pulse.wav')} volume={(fr) => interpolate(fr, [0, durationInFrames - fps, durationInFrames], [0.14, 0.14, 0], { extrapolateRight: 'clamp' })} />
        {beats.map((b, i) => {
          const opens = b.part === 'outro' || (b.part === 'chapter' && b.step === 0);
          const punch = b.part === 'chapter' && !!reel.chapters[b.chapter].steps[b.step].callout;
          return (
            <Sequence key={i} from={b.at} durationInFrames={b.frames + fps} layout="none">
              {voiceExists(reel.lang, b.vo) && <Audio src={staticFile(`voice/${voiceKey(reel.lang, b.vo)}.mp3`)} />}
              {i > 0 && <Audio src={staticFile(`audio/${opens ? 'whoosh' : punch ? 'ding' : 'pop'}.wav`)} volume={opens ? 0.5 : punch ? 0.35 : 0.3} />}
            </Sequence>
          );
        })}
      </AbsoluteFill>
    </LangContext.Provider>
  );
};
