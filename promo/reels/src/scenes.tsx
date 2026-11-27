import React from "react";
import {
  AbsoluteFill,
  Easing,
  Img,
  Interactive,
  interpolate,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import { BODY, C, HEAD } from "./theme";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const outExpo = Easing.bezier(0.16, 1, 0.3, 1);

// "*word*" renders in Forge Orange; "\n" breaks the line.
const Marked: React.FC<{ text: string }> = ({ text }) => (
  <>
    {text.split(/(\*[^*]+\*)/).map((part, i) =>
      part.startsWith("*") ? (
        <span key={i} style={{ color: C.orange }}>
          {part.slice(1, -1)}
        </span>
      ) : (
        <React.Fragment key={i}>{part}</React.Fragment>
      ),
    )}
  </>
);

export const Background: React.FC = () => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill
      style={{
        backgroundColor: C.bg,
        backgroundImage: `radial-gradient(1100px 900px at 50% ${interpolate(frame, [0, 900], [18, 30], clamp)}%, rgba(255,107,62,0.20), rgba(18,18,18,0) 70%)`,
      }}
    />
  );
};

// Headline that rises in; each line arrives a beat after the last.
const Headline: React.FC<{ text: string; size: number; delay?: number }> = ({
  text,
  size,
  delay = 0,
}) => {
  const frame = useCurrentFrame();
  return (
    <div style={{ fontFamily: HEAD, fontWeight: 700, fontSize: size, lineHeight: 1.08, color: C.text, letterSpacing: -1 }}>
      {text.split("\n").map((line, i) => (
        <div
          key={i}
          style={{
            opacity: interpolate(frame, [delay + i * 6, delay + i * 6 + 12], [0, 1], clamp),
            translate: interpolate(frame, [delay + i * 6, delay + i * 6 + 16], ["0px 40px", "0px 0px"], {
              ...clamp,
              easing: outExpo,
            }),
          }}
        >
          <Marked text={line} />
        </div>
      ))}
    </div>
  );
};

export type HookProps = { kicker?: string; text: string; strike?: string[] };

export const HookScene: React.FC<HookProps> = ({ kicker, text, strike }) => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ padding: "0 90px 200px", justifyContent: "center" }}>
      {kicker ? (
        <Interactive.Div
          name="Kicker"
          style={{
            fontFamily: BODY,
            fontWeight: 600,
            fontSize: 58,
            color: C.orange,
            marginBottom: 36,
            opacity: interpolate(frame, [0, 10], [0, 1], clamp),
          }}
        >
          {kicker}
        </Interactive.Div>
      ) : null}
      {strike ? (
        <div style={{ marginBottom: 48 }}>
          {strike.map((s, i) => {
            const start = 4 + i * 9;
            return (
              <div
                key={s}
                style={{
                  position: "relative",
                  display: "table",
                  fontFamily: HEAD,
                  fontWeight: 700,
                  fontSize: 84,
                  lineHeight: 1.25,
                  color: C.muted,
                  opacity: interpolate(frame, [start, start + 8], [0, 1], clamp),
                }}
              >
                {s}
                <div
                  style={{
                    position: "absolute",
                    left: -8,
                    top: "54%",
                    height: 10,
                    borderRadius: 999,
                    background: C.orange,
                    width: `${interpolate(frame, [start + 10, start + 18], [0, 104], { ...clamp, easing: outExpo })}%`,
                  }}
                />
              </div>
            );
          })}
        </div>
      ) : null}
      <Headline text={text} size={120} delay={strike ? 4 + strike.length * 9 + 10 : 0} />
    </AbsoluteFill>
  );
};

type Rect = [x: number, y: number, w: number, h: number]; // fractions of the image

export type ShotProps = {
  src: string; // under public/
  img: [number, number]; // natural size in px
  title: string;
  sub?: string;
  card: [number, number]; // on-screen viewport, px
  from?: Rect; // camera at the start (default: whole image)
  to?: Rect; // camera at the end
  mark?: Rect; // orange ring drawn over this region
  markAt?: number; // frame the ring appears
};

// Camera that keeps all of `rect` in view, fills the card with image
// (never an empty edge) and stops zooming at 1.3x the 2x capture.
const camera = (rect: Rect, img: [number, number], card: [number, number]) => {
  const [iw, ih] = img;
  const [cw, ch] = card;
  const rw = rect[2] * iw;
  const rh = rect[3] * ih;
  const s = Math.min(1.3, Math.max(Math.min(cw / rw, ch / rh), cw / iw, ch / ih));
  const cx = (rect[0] + rect[2] / 2) * iw * s;
  const cy = (rect[1] + rect[3] / 2) * ih * s;
  const tx = Math.min(0, Math.max(cw - iw * s, cw / 2 - cx));
  const ty = Math.min(0, Math.max(ch - ih * s, ch / 2 - cy));
  return { s, tx, ty };
};

export const ShotScene: React.FC<ShotProps> = ({ src, img, title, sub, card, from = [0, 0, 1, 1], to, mark, markAt = 24 }) => {
  const frame = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  // The camera arrives first; the ring pops once it has stopped.
  const t = interpolate(frame, [6, mark ? markAt : durationInFrames - 6], [0, 1], { ...clamp, easing: Easing.bezier(0.45, 0, 0.2, 1) });
  const end = to ?? from;
  const rect = from.map((v, i) => v + (end[i] - v) * t) as Rect;
  const { s, tx, ty } = camera(rect, img, card);

  const [cw, ch] = card;
  const ring = mark
    ? {
        left: tx + mark[0] * img[0] * s - 14,
        top: ty + mark[1] * img[1] * s - 14,
        width: mark[2] * img[0] * s + 28,
        height: mark[3] * img[1] * s + 28,
      }
    : null;

  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", paddingTop: 120, paddingBottom: 260 }}>
      <div style={{ width: 920 }}>
        <Headline text={title} size={88} />
      </div>
      <Interactive.Div
        name="Screenshot"
        style={{
          position: "relative",
          width: cw,
          height: ch,
          marginTop: 48,
          borderRadius: 32,
          overflow: "hidden",
          background: C.surface,
          border: "3px solid #3A3A3A",
          boxShadow: "0 40px 120px rgba(0,0,0,0.6)",
          opacity: interpolate(frame, [0, 10], [0, 1], clamp),
          scale: interpolate(frame, [0, 18], [0.94, 1], { ...clamp, easing: outExpo }),
        }}
      >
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
          }}
        />
        {ring ? (
          <div
            style={{
              position: "absolute",
              ...ring,
              borderRadius: 20,
              border: `6px solid ${C.orange}`,
              boxShadow: "0 0 0 2000px rgba(0,0,0,0.38), 0 0 40px rgba(255,107,62,0.7)",
              opacity: interpolate(frame, [markAt, markAt + 8], [0, 1], clamp),
              scale: interpolate(frame, [markAt, markAt + 14], [1.15, 1], { ...clamp, easing: outExpo }),
            }}
          />
        ) : null}
      </Interactive.Div>
      {sub ? (
        <Interactive.Div
          name="Sub"
          style={{
            width: 920,
            fontFamily: BODY,
            fontWeight: 600,
            fontSize: 48,
            lineHeight: 1.25,
            color: C.text,
            marginTop: 40,
            opacity: interpolate(frame, [16, 28], [0, 1], clamp),
            translate: interpolate(frame, [16, 30], ["0px 20px", "0px 0px"], { ...clamp, easing: outExpo }),
          }}
        >
          <Marked text={sub} />
        </Interactive.Div>
      ) : null}
    </AbsoluteFill>
  );
};

export type CtaProps = { line: string; action: string; foot: string };

export const CtaScene: React.FC<CtaProps> = ({ line, action, foot }) => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", padding: "0 90px", textAlign: "center" }}>
      <Img
        src={staticFile("icon.png")}
        style={{
          width: 220,
          height: 220,
          borderRadius: 52,
          scale: interpolate(frame, [0, 16], [0.6, 1], { ...clamp, easing: Easing.spring({ damping: 12 }), output: "perceptual-scale" }),
          opacity: interpolate(frame, [0, 6], [0, 1], clamp),
        }}
      />
      <div style={{ fontFamily: HEAD, fontWeight: 700, fontSize: 96, color: C.text, marginTop: 40 }}>ForgeForm</div>
      <div style={{ marginTop: 24 }}>
        <Headline text={line} size={60} delay={6} />
      </div>
      <Interactive.Div
        name="Action"
        style={{
          marginTop: 64,
          padding: "30px 56px",
          borderRadius: 999,
          background: C.orangeFill,
          color: C.text,
          fontFamily: BODY,
          fontWeight: 700,
          fontSize: 52,
          opacity: interpolate(frame, [14, 22], [0, 1], clamp),
          scale: interpolate(frame, [14, 28], [0.85, 1], { ...clamp, easing: Easing.spring({ damping: 10 }), output: "perceptual-scale" }),
        }}
      >
        {action}
      </Interactive.Div>
      <Interactive.Div
        name="Foot"
        style={{ marginTop: 40, fontFamily: BODY, fontWeight: 500, fontSize: 44, color: C.muted, opacity: interpolate(frame, [22, 32], [0, 1], clamp) }}
      >
        {foot}
      </Interactive.Div>
    </AbsoluteFill>
  );
};
