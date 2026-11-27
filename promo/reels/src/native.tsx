import React from "react";
import { AbsoluteFill, Easing, Img, interpolate, Sequence, staticFile, useCurrentFrame } from "remotion";
import { BODY, C, HEAD } from "./theme";
import type { Lang } from "./reels";
import { sizeOf, srcOf } from "./reels";

// Reels that look like a creator posted them, not like an ad: the screen
// fills the frame like a screen recording, captions are the platforms'
// own white-box style, taps show as a ripple, beats change by hard cut,
// and the app's name is a closing caption line instead of a logo card.

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const W = 1080;
const H = 1920;

type Rect = [number, number, number, number];
type L = Record<Lang, string>;

export type Beat = {
  frames: number;
  shot?: string; // omitted: a plain dark screen behind the caption
  rect?: Rect; // what of the screenshot to show (default: all of it)
  card?: number; // height of a full-width crop over a blurred copy; omitted: fill the frame
  chat?: { name: string; color?: string; messages: { text: L; me?: boolean; time: string; at?: number }[] }; // a chat thread instead of a screenshot
  note?: { title: L; lines: L[] }; // a plain note instead of a screenshot
  text: L;
  y?: number; // caption's top edge, px (default 330)
  tap?: { x: number; y: number; at: number }; // in screenshot fractions
};

export type NativeDef = { id: string; beats: Beat[] };

// Same camera rule as the ad reels: keep `rect` in view, never an empty edge.
const camera = (rect: Rect, img: [number, number], box: [number, number], maxZoom: number) => {
  const [iw, ih] = img;
  const [cw, ch] = box;
  const s = Math.min(maxZoom, Math.max(Math.min(cw / (rect[2] * iw), ch / (rect[3] * ih)), cw / iw, ch / ih));
  const cx = (rect[0] + rect[2] / 2) * iw * s;
  const cy = (rect[1] + rect[3] / 2) * ih * s;
  return {
    s,
    tx: Math.min(0, Math.max(cw - iw * s, cw / 2 - cx)),
    ty: Math.min(0, Math.max(ch - ih * s, ch / 2 - cy)),
  };
};

const Screen: React.FC<{ src: string; img: [number, number]; rect: Rect; box: [number, number]; maxZoom: number; filter?: string; tap?: Beat["tap"] }> = ({
  src,
  img,
  rect,
  box,
  maxZoom,
  filter,
  tap,
}) => {
  const frame = useCurrentFrame();
  const { s, tx, ty } = camera(rect, img, box, maxZoom);
  // A slow push-in, the way a hand-held screen recording drifts.
  const push = interpolate(frame, [0, 90], [1, 1.04], clamp);
  return (
    <div style={{ position: "relative", width: box[0], height: box[1], overflow: "hidden" }}>
      <div style={{ position: "absolute", inset: 0, scale: push, transformOrigin: "50% 50%" }}>
        <Img
          src={staticFile(src)}
          style={{
            position: "absolute",
            left: 0,
            top: 0,
            width: img[0],
            height: img[1],
            maxWidth: "none",
            transformOrigin: "0 0",
            transform: `translate(${tx}px, ${ty}px) scale(${s})`,
            filter,
          }}
        />
        {tap ? (
          <div
            style={{
              position: "absolute",
              left: tx + tap.x * img[0] * s - 60,
              top: ty + tap.y * img[1] * s - 60,
              width: 120,
              height: 120,
              borderRadius: 999,
              background: "rgba(255,255,255,0.35)",
              border: "5px solid rgba(255,255,255,0.9)",
              opacity: interpolate(frame, [tap.at, tap.at + 3, tap.at + 14], [0, 1, 0], clamp),
              scale: interpolate(frame, [tap.at, tap.at + 14], [0.5, 1.3], { ...clamp, easing: Easing.out(Easing.quad) }),
            }}
          />
        ) : null}
      </div>
    </div>
  );
};

// The platforms' caption style: white box per line, black bold text, centred.
const Caption: React.FC<{ text: string; y: number }> = ({ text, y }) => {
  const frame = useCurrentFrame();
  return (
    <div
      style={{
        position: "absolute",
        top: y,
        left: 80,
        width: 840,
        textAlign: "center",
        scale: interpolate(frame, [0, 4], [0.92, 1], clamp),
      }}
    >
      {text.split("\n").map((line, i) => (
        <div key={i} style={{ marginBottom: 6 }}>
          <span
            style={{
              display: "inline",
              background: "#FFFFFF",
              color: "#111111",
              fontFamily: BODY,
              fontWeight: 700,
              fontSize: 60,
              lineHeight: 1.45,
              padding: "6px 22px",
              borderRadius: 14,
              boxDecorationBreak: "clone",
              WebkitBoxDecorationBreak: "clone",
            }}
          >
            {line}
          </span>
        </div>
      ))}
    </div>
  );
};

// A thread drawn in the console's own chat style (console/chat.webp):
// charcoal bar, the client's initials in a green circle, the coach's
// messages in the orange fill. Sharp at any size, and it says what the
// beat needs, which no seeded screenshot does.
const ChatThread: React.FC<{ chat: NonNullable<Beat["chat"]>; lang: Lang }> = ({ chat, lang }) => {
  const frame = useCurrentFrame();
  const initials = chat.name
    .split(" ")
    .map((w) => w[0])
    .join("");
  return (
    <AbsoluteFill style={{ backgroundColor: C.bg }}>
      <div style={{ height: 230, background: "#333333", display: "flex", alignItems: "flex-end", gap: 28, padding: "0 40px 36px" }}>
        <div style={{ fontFamily: BODY, fontSize: 56, color: C.text, lineHeight: 1 }}>←</div>
        <div
          style={{
            width: 88,
            height: 88,
            borderRadius: 999,
            background: chat.color ?? "#43A047",
            color: C.text,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            fontFamily: HEAD,
            fontWeight: 700,
            fontSize: 34,
          }}
        >
          {initials}
        </div>
        <div style={{ fontFamily: HEAD, fontWeight: 700, fontSize: 46, color: C.text, paddingBottom: 14 }}>{chat.name}</div>
      </div>
      <div style={{ textAlign: "center", fontFamily: BODY, fontWeight: 600, fontSize: 34, color: C.muted, marginTop: 420 }}>
        {lang === "de" ? "Heute" : "Today"}
      </div>
      <div style={{ padding: "24px 40px" }}>
        {chat.messages.map((m, i) => {
          const at = m.at ?? -10; // no `at`: already in the thread when the beat starts
          return (
            <div
              key={i}
              style={{
                display: "flex",
                flexDirection: "column",
                alignItems: m.me ? "flex-end" : "flex-start",
                marginTop: 28,
                opacity: interpolate(frame, [at, at + 4], [0, 1], clamp),
                translate: interpolate(frame, [at, at + 10], ["0px 30px", "0px 0px"], { ...clamp, easing: Easing.out(Easing.quad) }),
              }}
            >
              <div
                style={{
                  maxWidth: 820,
                  padding: "26px 34px",
                  borderRadius: 34,
                  background: m.me ? C.orangeFill : "#262626",
                  color: C.text,
                  fontFamily: BODY,
                  fontWeight: 500,
                  fontSize: 50,
                  lineHeight: 1.3,
                }}
              >
                {m.text[lang]}
              </div>
              <div style={{ fontFamily: BODY, fontSize: 30, color: C.muted, marginTop: 10 }}>{m.time}</div>
            </div>
          );
        })}
      </div>
      <div style={{ position: "absolute", left: 40, right: 40, bottom: 120, display: "flex", alignItems: "center", gap: 24 }}>
        <div style={{ fontFamily: BODY, fontSize: 64, color: C.muted, lineHeight: 1 }}>+</div>
        <div style={{ flex: 1, height: 104, borderRadius: 20, border: "3px solid #555", display: "flex", alignItems: "center", padding: "0 32px", fontFamily: BODY, fontSize: 42, color: C.muted }}>
          {lang === "de" ? "Nachricht" : "Message"}
        </div>
        <div style={{ width: 104, height: 104, borderRadius: 999, background: C.orangeFill }} />
      </div>
    </AbsoluteFill>
  );
};

// A plain note, the kind people log their sets in (no particular app's look).
const Note: React.FC<{ note: NonNullable<Beat["note"]>; lang: Lang }> = ({ note, lang }) => (
  <AbsoluteFill style={{ backgroundColor: "#1C1C1E", padding: "560px 90px 0" }}>
    <div style={{ fontFamily: BODY, fontWeight: 700, fontSize: 64, color: C.text, marginBottom: 28 }}>{note.title[lang]}</div>
    {note.lines.map((l, i) => (
      <div key={i} style={{ fontFamily: BODY, fontWeight: 500, fontSize: 54, lineHeight: 1.5, color: "#E6E6E6" }}>
        {l[lang]}
      </div>
    ))}
  </AbsoluteFill>
);

const BeatView: React.FC<{ beat: Beat; lang: Lang }> = ({ beat, lang }) => {
  const img = beat.shot ? sizeOf(beat.shot, lang) : null;
  const src = beat.shot ? srcOf(beat.shot, lang) : null;
  const rect = beat.rect ?? [0, 0, 1, 1];
  return (
    <AbsoluteFill style={{ backgroundColor: "#0E0E0E" }}>
      {img && src ? (
        beat.card ? (
          <>
            <Screen src={src} img={img} rect={rect} box={[W, H]} maxZoom={4} filter="blur(28px) brightness(0.45)" />
            <div style={{ position: "absolute", left: 0, top: (H - beat.card) / 2 + 80 }}>
              <Screen src={src} img={img} rect={rect} box={[W, beat.card]} maxZoom={1.7} tap={beat.tap} />
            </div>
          </>
        ) : (
          <Screen
            src={src}
            img={img}
            rect={rect}
            box={[W, H]}
            maxZoom={1.7}
            tap={beat.tap}
          />
        )
      ) : beat.chat ? (
        <ChatThread chat={beat.chat} lang={lang} />
      ) : beat.note ? (
        <Note note={beat.note} lang={lang} />
      ) : null}
      <Caption text={beat.text[lang]} y={beat.y ?? 330} />
    </AbsoluteFill>
  );
};

export const nativeFrames = (def: NativeDef) => def.beats.reduce((n, b) => n + b.frames, 0);

// Hard cuts: one Sequence per beat, back to back.
export const NativeReel: React.FC<{ def: NativeDef; lang: Lang }> = ({ def, lang }) => {
  let from = 0;
  return (
    <AbsoluteFill style={{ backgroundColor: "#0E0E0E" }}>
      {def.beats.map((beat, i) => {
        const seq = (
          <Sequence key={i} from={from} durationInFrames={beat.frames}>
            <BeatView beat={beat} lang={lang} />
          </Sequence>
        );
        from += beat.frames;
        return seq;
      })}
    </AbsoluteFill>
  );
};
