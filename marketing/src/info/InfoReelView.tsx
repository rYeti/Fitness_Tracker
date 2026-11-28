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

// What a creator's post is made of (docs/marketing/video-engine.md §10): their phone's notes,
// the list typed line by line, and a cut to a screen recording whenever the app is shown, with
// the platform's own text boxes and subtitles over it. No brand colour, no heading face, no
// device mockup, no logo: the only amber is the Notes app's own.
const INTER = 'Inter, sans-serif';
const INK = '#111111';
const GREY = '#8a8a8e';
const AMBER = '#D9A000'; // the Notes app's accent
const MARKER = '#FFE27A'; // a highlighter over the takeaway
const LEFT = SAFE.left, TEXT_W = WIDTH - SAFE.left - SAFE.right;

// ── text helpers ───────────────────────────────────────────────────────────────────────────

/** "{y:20 g} Protein" with the marked words bold (Notes has bold, not colours), cut at `chars`. */
const Typed: React.FC<{ text: string; chars?: number }> = ({ text, chars = Infinity }) => {
  let left = chars;
  return (
    <>{text.split(/(\{[ygrb]:[^}]*\})/g).filter(Boolean).map((p, i) => {
      const m = p.match(/^\{[ygrb]:(.*)\}$/);
      const s = m ? m[1] : p;
      const shown = s.slice(0, Math.max(0, left));
      left -= s.length;
      return m ? <b key={i} style={{ fontWeight: 800 }}>{shown}</b> : <span key={i}>{shown}</span>;
    })}</>
  );
};

/** How many characters are typed `since` frames into a line: quick, like someone who types a lot. */
const typedChars = (since: number) => Math.floor(Math.max(0, since - 2) * 2.4);

const Cursor: React.FC<{ frame: number }> = ({ frame }) => (
  <span style={{ display: 'inline-block', width: 5, height: '1.05em', marginLeft: 4, verticalAlign: '-0.15em', background: AMBER, opacity: Math.floor(frame / 15) % 2 ? 0 : 1 }} />
);

/** What a step writes into the note, as one line of text. */
const lineOf = (step: Step, fmt: (n: number, d?: number) => string): { text: string; kind: 'line' | 'marker' | 'note' } | null => {
  if (step.callout) return { text: stripMarks(step.callout), kind: 'marker' };
  if (step.line) return { text: step.line, kind: 'line' };
  if (step.item && step.item.kind !== 'screen') {
    const it = step.item;
    if (it.kind === 'stat') return { text: `${it.label}: {y:${it.value}}`, kind: 'line' };
    if (it.kind === 'exercise') return { text: `${it.name} – {y:${it.dose}} (${it.muscle})`, kind: 'line' };
    return { text: `${it.name}, ${fmt(it.grams)} g – {y:${fmt(it.protein, 1)} g Protein}, ${fmt(it.kcal)} kcal`, kind: 'line' };
  }
  if (step.note) return { text: step.note, kind: 'note' };
  return null;
};

/**
 * A step's line, except that a food or an exercise shown over its own app screen is only named:
 * its numbers are the app's, on screen (and the app rounds them its own way).
 */
const stepLine = (step: Step, fmt: (n: number, d?: number) => string) => {
  const it = step.screen && step.item && step.item.kind !== 'screen' && step.item.kind !== 'stat' ? step.item : undefined;
  if (!it) return lineOf(step, fmt);
  return { text: it.kind === 'food' ? `${it.name}, ${fmt(it.grams)} g` : `${it.name} – {y:${it.dose}}`, kind: 'line' as const };
};

/** The list item a chapter opens: "1. Einladen" when its heading carries a number, else a bullet. */
const itemOf = (chapter: Chapter) => {
  const n = chapter.heading.match(/\d+/)?.[0];
  const what = chapter.tag ?? chapter.heading;
  return n ? `${n}. ${what}` : `• ${what}`;
};

// ── the note ───────────────────────────────────────────────────────────────────────────────

type NoteLine = { text: string; kind: 'title' | 'item' | 'line' | 'marker' | 'note'; since: number };

const SIZE = { title: 88, item: 64, line: 54, marker: 58, note: 38 } as const;
const PER_LINE = { title: 18, item: 24, line: 30, marker: 28, note: 44 } as const; // characters per row at that size
const heightOf = (l: NoteLine) => Math.ceil(stripMarks(l.text).length / PER_LINE[l.kind]) * SIZE[l.kind] * 1.25 + (l.kind === 'item' ? 34 : 16);

/** The phone's Notes app: the list so far, the newest line being typed, scrolled to keep it in view. */
const NOTE_TOP = 330;
/** Where the note's text ends on screen, after scrolling to keep the newest line in view. */
const noteEnd = (lines: NoteLine[], reserve = 0) => {
  const total = lines.reduce((h, l) => h + heightOf(l), 0);
  const scroll = Math.max(0, total - (1920 - NOTE_TOP - SAFE.bottom - 40 - reserve));
  return { scroll, end: NOTE_TOP + total - scroll };
};

const Note: React.FC<{ lines: NoteLine[]; frame: number; reserve?: number }> = ({ lines, frame, reserve = 0 }) => {
  const top = NOTE_TOP;
  const { scroll } = noteEnd(lines, reserve);
  const last = lines.length - 1;
  return (
    <AbsoluteFill style={{ background: '#fff', fontFamily: INTER, color: INK }}>
      <div style={{ position: 'absolute', top: SAFE.top, left: LEFT, right: SAFE.left, display: 'flex', justifyContent: 'space-between', color: AMBER, fontSize: 44, fontWeight: 500 }}>
        <span>‹ Notizen</span><span style={{ fontWeight: 600 }}>Fertig</span>
      </div>
      <div style={{ position: 'absolute', top: SAFE.top + 92, left: 0, right: 0, textAlign: 'center', color: GREY, fontSize: 30, fontWeight: 500 }}>28. November 2026 um 21:14</div>
      <div style={{ position: 'absolute', top, left: LEFT, width: TEXT_W + 50, bottom: SAFE.bottom, overflow: 'hidden' }}>
        <div style={{ transform: `translateY(${-scroll}px)` }}>
          {lines.map((l, i) => {
            const chars = typedChars(l.since);
            const typing = i === last && chars < stripMarks(l.text).length;
            return (
              <div key={i} style={{ fontSize: SIZE[l.kind], lineHeight: 1.25, fontWeight: l.kind === 'title' ? 800 : l.kind === 'item' ? 700 : 500,
                color: l.kind === 'note' ? GREY : INK, marginTop: l.kind === 'item' ? 34 : 16, paddingLeft: l.kind === 'line' || l.kind === 'marker' || l.kind === 'note' ? 56 : 0 }}>
                <span style={l.kind === 'marker' ? { background: MARKER, padding: '0 8px', boxDecorationBreak: 'clone', WebkitBoxDecorationBreak: 'clone', fontWeight: 700 } : undefined}>
                  <Typed text={l.text} chars={chars} />
                </span>
                {(typing || (i === last && Math.floor(frame / 15) % 2 === 0)) && <Cursor frame={typing ? 0 : frame} />}
              </div>
            );
          })}
        </div>
      </div>
    </AbsoluteFill>
  );
};

// ── the platform's text ────────────────────────────────────────────────────────────────────

/** A text box as TikTok and Reels draw it: white box, black text (or black box over a white page). */
const TextBox: React.FC<{ text: string; top: number; dark?: boolean; t?: number }> = ({ text, top, dark, t = 1 }) => (
  <div style={{ position: 'absolute', top, left: SAFE.left - 20, right: SAFE.right - 40, textAlign: 'center', opacity: t > 0 ? 1 : 0 }}>
    <span style={{ display: 'inline', background: dark ? '#000' : '#fff', color: dark ? '#fff' : '#000', fontFamily: INTER, fontWeight: 800, fontSize: 60,
      lineHeight: 1.42, padding: '6px 22px', borderRadius: 14, boxDecorationBreak: 'clone', WebkitBoxDecorationBreak: 'clone' }}>{text}</span>
  </div>
);

const OUTLINE = [[-3, -3], [3, -3], [-3, 3], [3, 3], [0, -4], [0, 4], [-4, 0], [4, 0]].map(([x, y]) => `${x}px ${y}px 0 #000`).join(',');

/** Subtitles of the narration: a few words at a time, white with a black outline. */
const Subtitles: React.FC<{ vo: string; since: number; frames: number; high?: boolean }> = ({ vo, since, frames, high }) => {
  const chunks = vo.split(/(?<=[.,:;?!])\s+/).flatMap((c) => {
    const w = c.split(/\s+/);
    return w.length <= 6 ? [c] : [w.slice(0, Math.ceil(w.length / 2)).join(' '), w.slice(Math.ceil(w.length / 2)).join(' ')];
  });
  const total = chunks.reduce((n, c) => n + c.length, 0);
  let at = 0, shown = chunks[chunks.length - 1];
  for (const c of chunks) { const len = (c.length / total) * frames; if (since < at + len) { shown = c; break; } at += len; }
  return (
    <div style={{ position: 'absolute', ...(high ? { top: 520 } : { bottom: SAFE.bottom + 40 }), left: SAFE.left, right: SAFE.right - 40, textAlign: 'center', fontFamily: INTER, fontWeight: 800, fontSize: 60, lineHeight: 1.2, color: '#fff', textShadow: OUTLINE }}>
      {shown}
    </div>
  );
};

// ── the screen recordings ──────────────────────────────────────────────────────────────────

/** The app on a phone, recorded full screen: it scrolls to the part that matters and a tap lands on it. */
const Recording: React.FC<{ item: Extract<Item, { kind: 'screen' }>; since: number }> = ({ item, since }) => {
  const lang = useContext(LangContext);
  const shot = `${lang}/${item.shot}`;
  const zoom = 1.08; // a recording is never pixel-exact either
  const w = WIDTH * zoom, h = w * ratioOf(shot);
  const mid = (item.focus.y + item.focus.h / 2) * h;
  const target = Math.max(0, Math.min(h - 1920, mid - 1920 * 0.52));
  const y = target * progress(since, 4, 26);
  const tap = progress(since, 24, 40);
  const tx = (item.focus.x + Math.min(item.focus.w, 0.4) / 2) * w - (w - WIDTH) / 2, ty = mid - y;
  return (
    <AbsoluteFill style={{ background: '#fff', overflow: 'hidden' }}>
      <Img src={shotSrc(shot)} style={{ position: 'absolute', left: -(w - WIDTH) / 2, top: -y, width: w, height: h }} />
      {tap > 0 && tap < 1 && (
        <div style={{ position: 'absolute', left: tx - 70, top: ty - 70, width: 140, height: 140, borderRadius: 70, background: `rgba(255,255,255,${0.45 * (1 - tap)})`,
          border: `5px solid rgba(120,120,120,${0.7 * (1 - tap)})`, transform: `scale(${0.6 + 0.6 * tap})` }} />
      )}
    </AbsoluteFill>
  );
};

/** The same console in a browser at a desk: the window whole first, then zoomed in like Ctrl +. */
const Browser: React.FC<{ item: Extract<Item, { kind: 'screen' }>; since: number }> = ({ item, since }) => {
  const lang = useContext(LangContext);
  const shot = `${lang}/${item.shot}`;
  const pct = (v: number) => `${v * 100}%`;
  const zoom = 1 + (Math.min(1.9, 0.75 / item.focus.w) - 1) * interpolate(since, [24, 60], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });
  return (
    <AbsoluteFill style={{ background: '#1c1c1e', justifyContent: 'center', padding: '0 40px' }}>
      <div style={{ borderRadius: 18, overflow: 'hidden', background: '#2a2a2c', boxShadow: '0 20px 60px rgba(0,0,0,0.6)' }}>
        <div style={{ height: 64, display: 'flex', alignItems: 'center', gap: 12, padding: '0 20px' }}>
          {['#ff5f57', '#febc2e', '#28c840'].map((c) => <div key={c} style={{ width: 16, height: 16, borderRadius: 8, background: c }} />)}
          <div style={{ flex: 1, marginLeft: 16, height: 40, borderRadius: 20, background: '#1a1a1c', display: 'flex', alignItems: 'center', padding: '0 20px', gap: 10,
            fontFamily: INTER, fontWeight: 600, fontSize: 24, color: '#d8d8d8' }}>
            <svg width="18" height="22" viewBox="0 0 18 22"><rect x="1" y="9" width="16" height="12" rx="3" fill="#bdbdbd" /><path d="M4.5 9V6.5a4.5 4.5 0 0 1 9 0V9" stroke="#bdbdbd" strokeWidth="2.5" fill="none" /></svg>
            app.forgeform.de
          </div>
        </div>
        <div style={{ width: '100%', aspectRatio: `1 / ${ratioOf(shot)}`, overflow: 'hidden', position: 'relative', background: '#fff' }}>
          <div style={{ position: 'absolute', inset: 0, transform: `scale(${zoom})`, transformOrigin: `${pct(item.focus.x + item.focus.w / 2)} ${pct(item.focus.y + item.focus.h / 2)}` }}>
            <Img src={shotSrc(shot)} style={{ width: '100%', height: '100%', display: 'block' }} />
          </div>
        </div>
      </div>
    </AbsoluteFill>
  );
};

// ── the reel ───────────────────────────────────────────────────────────────────────────────

const voiceExists = (lang: string, text: string) => (manifest as Record<string, number>)[voiceKey(lang, text)] !== undefined;

/** The note as it stands at beat `upTo`: the title, then each chapter's item and the lines its steps wrote. */
function noteUpTo(reel: InfoReel, beats: Beat[], now: Beat, f: number, fmt: (n: number, d?: number) => string): NoteLine[] {
  const lines: NoteLine[] = [{ text: reel.title, kind: 'title', since: f - beats[0].at }];
  for (const b of beats) {
    if (b.at > now.at || b.part !== 'chapter') continue;
    const chapter = reel.chapters[b.chapter];
    const since = f - b.at;
    if (b.step === 0) lines.push({ text: itemOf(chapter), kind: 'item', since: since + 99 }); // the item is there as the chapter opens
    const l = stepLine(chapter.steps[b.step], fmt);
    if (l) lines.push({ ...l, since });
  }
  return lines;
}

/**
 * The app screen behind a chapter beat: the step's own, else the nearest one in its chapter
 * (earlier first), so the app stays on screen while the lesson's lines land over it. `from` is
 * the step whose screen it is. A chapter with no screen at all is shown as the note.
 */
function screenAt(reel: InfoReel, b: Extract<Beat, { part: 'chapter' }>) {
  const steps = reel.chapters[b.chapter].steps;
  const own = (i: number): Extract<Item, { kind: 'screen' }> | undefined => {
    const s = steps[i];
    if (s.item?.kind === 'screen') return s.item;
    return s.screen ? { kind: 'screen', ...s.screen } : undefined;
  };
  for (let i = b.step; i >= 0; i--) { const sc = own(i); if (sc) return { screen: sc, from: i }; }
  for (let i = b.step + 1; i < steps.length; i++) { const sc = own(i); if (sc) return { screen: sc, from: i }; }
  return undefined;
}

/** A lesson line over the recording: a white box, or the highlighter for the takeaway. */
const LineBox: React.FC<{ text: string; marker?: boolean; t: number; low: boolean }> = ({ text, marker, t, low }) => (
  <div style={{ position: 'absolute', ...(low ? { bottom: SAFE.bottom + 40 } : { top: 520 }), left: SAFE.left - 20, right: SAFE.right - 40, textAlign: 'center',
    transform: `scale(${0.9 + 0.1 * t})`, opacity: t > 0.05 ? 1 : 0 }}>
    <span style={{ display: 'inline', background: marker ? MARKER : '#fff', color: '#000', fontFamily: INTER, fontWeight: 600, fontSize: 64, lineHeight: 1.42,
      padding: '8px 24px', borderRadius: 14, boxDecorationBreak: 'clone', WebkitBoxDecorationBreak: 'clone', boxShadow: '0 8px 30px rgba(0,0,0,0.35)' }}>
      <Typed text={text} />
    </span>
  </div>
);

/** Whether a recording's focus ends up in the lower part of the screen, where the subtitles sit. */
const focusLow = (item: Extract<Item, { kind: 'screen' }>, lang: string) => {
  const h = WIDTH * 1.08 * ratioOf(`${lang}/${item.shot}`);
  const mid = (item.focus.y + item.focus.h / 2) * h;
  return mid - Math.max(0, Math.min(h - 1920, mid - 1920 * 0.52)) > 1150;
};

export const InfoReelView: React.FC<{ video: InfoReel; hook?: number }> = ({ video: reel, hook = 0 }) => {
  const f = useCurrentFrame();
  const { fps, durationInFrames } = useVideoConfig();
  const fmt = useNumber();
  const { beats } = beatsOf(reel, hook);
  const now = [...beats].reverse().find((b) => f >= b.at) ?? beats[0];
  const since = f - now.at;
  const step = now.part === 'chapter' ? reel.chapters[now.chapter].steps[now.step] : undefined;
  const shown = now.part === 'chapter' ? screenAt(reel, now) : undefined;

  let view: React.ReactNode;
  if (shown && now.part === 'chapter') {
    const { screen, from } = shown;
    const chapter = reel.chapters[now.chapter];
    const desk = screen.shot.startsWith('console-desktop');
    const line = stepLine(step!, fmt);
    // the recording keeps running while the same screen stays up, so it doesn't jump back each beat
    const screenSince = f - beats.find((b) => b.part === 'chapter' && b.chapter === now.chapter && b.step === from)!.at;
    view = (
      <>
        {desk ? <Browser item={screen} since={screenSince} /> : <Recording item={screen} since={screenSince} />}
        <TextBox text={desk ? 'Geht auch am Rechner, im Browser' : itemOf(chapter).replace(/^• /, '')} top={SAFE.top + 40} dark />
        {line && line.kind !== 'note'
          ? <LineBox text={line.text} marker={line.kind === 'marker'} t={enter(since)} low={!focusLow(screen, reel.lang)} />
          : <Subtitles vo={now.vo} since={since} frames={now.frames} high={!desk && focusLow(screen, reel.lang)} />}
        {line?.kind === 'note' && <div style={{ position: 'absolute', top: SAFE.top + 140, left: SAFE.left, right: SAFE.right - 40, textAlign: 'center', fontFamily: INTER, fontWeight: 700, fontSize: 30, color: '#fff', textShadow: OUTLINE }}>{line.text}</div>}
      </>
    );
  } else {
    const lines = noteUpTo(reel, beats, now, f, fmt);
    view = (
      <>
        <Note lines={lines} frame={f} reserve={now.part === 'outro' ? 300 : 0} />
        {now.part === 'intro' && now.step === 1 && <TextBox text={stripMarks(reel.hooks[hook] ?? reel.hooks[0])} top={1180} dark t={enter(since)} />}
        {now.part === 'outro' && <TextBox text={reel.outro.keyword ? `${stripMarks(reel.outro.ask)} Kommentier „${reel.outro.keyword}“` : stripMarks(reel.outro.ask)} top={noteEnd(lines, 300).end + 50} dark t={enter(since)} />}
      </>
    );
  }
  return (
    <LangContext.Provider value={reel.lang}>
      <AbsoluteFill>
        {view}
        {/* the bed sits well under the voice, and fades over the last second */}
        <Audio src={staticFile('audio/pulse.wav')} volume={(fr) => interpolate(fr, [0, durationInFrames - fps, durationInFrames], [0.12, 0.12, 0], { extrapolateRight: 'clamp' })} />
        {beats.map((b, i) => (
          <Sequence key={i} from={b.at} durationInFrames={b.frames + fps} layout="none">
            {voiceExists(reel.lang, b.vo) && <Audio src={staticFile(`voice/${voiceKey(reel.lang, b.vo)}.mp3`)} />}
          </Sequence>
        ))}
      </AbsoluteFill>
    </LangContext.Provider>
  );
};
