import React from "react";
import { AbsoluteFill, Easing, Img, interpolate, Sequence, staticFile, useCurrentFrame } from "remotion";
import { BODY } from "./theme";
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
  blur?: boolean; // dim and blur the screen behind a set-up caption (fills the frame; ignores card)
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
              fontFamily: `${BODY}, "Noto Color Emoji"`,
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

const BeatView: React.FC<{ beat: Beat; lang: Lang }> = ({ beat, lang }) => {
  const img = beat.shot ? sizeOf(beat.shot, lang) : null;
  const src = beat.shot ? srcOf(beat.shot, lang) : null;
  const rect = beat.rect ?? [0, 0, 1, 1];
  return (
    <AbsoluteFill style={{ backgroundColor: "#0E0E0E" }}>
      {img && src ? (
        beat.card && !beat.blur ? (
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
            maxZoom={beat.blur ? 4 : 1.7}
            tap={beat.tap}
            filter={beat.blur ? "blur(14px) brightness(0.5)" : undefined}
          />
        )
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
