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

// Text stays inside the area Reels, TikTok and Shorts leave uncovered:
// clear of the top bar, the caption/username block at the bottom and the
// like/comment column on the right (docs: README, "Safe area").
// Top and bottom are the largest of the three platforms' margins (Shorts
// at the top, all three at the bottom); the right keeps Reels' button
// column clear (Shorts reserves 192, but titles are left-aligned and
// rarely reach that far).
export const SAFE = { top: 288, bottom: 672, left: 80, right: 160 };
const TEXT_W = 1080 - SAFE.left - SAFE.right;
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
    <AbsoluteFill style={{ padding: `${SAFE.top}px ${SAFE.right}px ${SAFE.bottom}px ${SAFE.left}px`, justifyContent: "center" }}>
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
                  fontSize: 72,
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
      <Headline text={text} size={96} delay={strike ? 4 + strike.length * 9 + 10 : 0} />
    </AbsoluteFill>
  );
};

// The name on screen from the first shot on, not only on the end card.
const Brand: React.FC = () => (
  <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
    <Img src={staticFile("icon.png")} style={{ width: 52, height: 52, borderRadius: 12 }} />
    <div style={{ fontFamily: HEAD, fontWeight: 700, fontSize: 36, color: C.muted }}>ForgeForm</div>
  </div>
);

const Stamp: React.FC<{ text: string }> = ({ text }) => {
  const frame = useCurrentFrame();
  return (
    <div
      style={{
        display: "inline-block",
        padding: "6px 22px",
        borderRadius: 999,
        background: C.card,
        border: `3px solid ${C.orange}`,
        color: C.text,
        fontFamily: HEAD,
        fontWeight: 700,
        fontSize: 44,
        opacity: interpolate(frame, [0, 8], [0, 1], clamp),
      }}
    >
      {text}
    </div>
  );
};

// Title, optional time chip and supporting line, left-aligned in the safe area.
const TextBlock: React.FC<{ stamp?: string; title: string; sub?: string }> = ({ stamp, title, sub }) => {
  const frame = useCurrentFrame();
  return (
    <div style={{ width: TEXT_W, alignSelf: "flex-start", marginLeft: SAFE.left }}>
      <div style={{ display: "flex", alignItems: "center", gap: 20, marginBottom: 20 }}>
        <Brand />
        {stamp ? <Stamp text={stamp} /> : null}
      </div>
      <Headline text={title} size={84} />
      {sub ? (
        <Interactive.Div
          name="Sub"
          style={{
            fontFamily: BODY,
            fontWeight: 600,
            fontSize: 44,
            lineHeight: 1.25,
            color: C.muted,
            marginTop: 16,
            opacity: interpolate(frame, [10, 22], [0, 1], clamp),
          }}
        >
          <Marked text={sub} />
        </Interactive.Div>
      ) : null}
    </div>
  );
};

type Rect = [x: number, y: number, w: number, h: number]; // fractions of the image

export type ShotProps = {
  src: string; // under public/
  img: [number, number]; // natural size in px
  title: string;
  sub?: string;
  stamp?: string; // a time chip above the title ("07:30")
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

export const ShotScene: React.FC<ShotProps> = ({ src, img, title, sub, stamp, card, from = [0, 0, 1, 1], to, mark, markAt = 24 }) => {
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
    <AbsoluteFill style={{ alignItems: "center", paddingTop: SAFE.top }}>
      <TextBlock stamp={stamp} title={title} sub={sub} />
      <Interactive.Div
        name="Screenshot"
        style={{
          position: "relative",
          width: cw,
          height: ch,
          marginTop: 40,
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
    </AbsoluteFill>
  );
};

export type CtaProps = { line: string; action: string; foot: string };


export const CtaScene: React.FC<CtaProps> = ({ line, action, foot }) => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", padding: `${SAFE.top}px 90px ${SAFE.bottom - 80}px`, textAlign: "center" }}>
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

export type ChatProps = {
  title: string;
  name: string; // the demo client, as named in the seeded screenshots
  messages: { text: string; me?: boolean }[]; // me = the coach
};

// A neutral chat thread (ForgeForm's own colours, no messenger's look):
// bubbles arrive one at a time, the way a message lands on a phone.
export const ChatScene: React.FC<ChatProps> = ({ title, name, messages }) => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ alignItems: "center", paddingTop: SAFE.top }}>
      <TextBlock title={title} />
      <div
        style={{
          width: 900,
          marginTop: 56,
          borderRadius: 32,
          background: C.surface,
          border: "3px solid #3A3A3A",
          padding: "28px 32px 40px",
          opacity: interpolate(frame, [0, 10], [0, 1], clamp),
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 20, marginBottom: 28 }}>
          <div
            style={{
              width: 72,
              height: 72,
              borderRadius: 999,
              background: "#2E7D32",
              color: C.text,
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              fontFamily: HEAD,
              fontWeight: 700,
              fontSize: 30,
            }}
          >
            {name
              .split(" ")
              .map((w) => w[0])
              .join("")}
          </div>
          <div style={{ fontFamily: BODY, fontWeight: 700, fontSize: 44, color: C.text }}>{name}</div>
        </div>
        {messages.map((m, i) => {
          const at = 12 + i * 18;
          return (
            <div key={i} style={{ display: "flex", justifyContent: m.me ? "flex-end" : "flex-start", marginTop: 20 }}>
              <div
                style={{
                  maxWidth: 640,
                  padding: "22px 30px",
                  borderRadius: 28,
                  borderBottomLeftRadius: m.me ? 28 : 8,
                  borderBottomRightRadius: m.me ? 8 : 28,
                  background: m.me ? C.orangeFill : C.card,
                  color: C.text,
                  fontFamily: BODY,
                  fontWeight: 500,
                  fontSize: 46,
                  lineHeight: 1.25,
                  opacity: interpolate(frame, [at, at + 6], [0, 1], clamp),
                  scale: interpolate(frame, [at, at + 12], [0.8, 1], { ...clamp, easing: Easing.spring({ damping: 12 }), output: "perceptual-scale" }),
                  transformOrigin: m.me ? "right bottom" : "left bottom",
                }}
              >
                {m.text}
              </div>
            </div>
          );
        })}
      </div>
    </AbsoluteFill>
  );
};

export type Panel = { src: string; img: [number, number]; rect: Rect; height: number; label: string };

// Two crops stacked with an arrow between them: what one side does, and
// what the other side sees.
export const StackScene: React.FC<{ title: string; panels: [Panel, Panel] }> = ({ title, panels }) => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ alignItems: "center", paddingTop: SAFE.top }}>
      <TextBlock title={title} />
      {panels.map((p, i) => {
        const at = i === 0 ? 4 : 34;
        const { s, tx, ty } = camera(p.rect, p.img, [960, p.height]);
        return (
          <React.Fragment key={i}>
            {i === 1 ? (
              <div
                style={{
                  fontFamily: HEAD,
                  fontWeight: 700,
                  fontSize: 64,
                  lineHeight: 1,
                  color: C.orange,
                  margin: "12px 0",
                  opacity: interpolate(frame, [26, 32], [0, 1], clamp),
                  translate: interpolate(frame, [26, 36], ["0px -16px", "0px 0px"], { ...clamp, easing: outExpo }),
                }}
              >
                ↓
              </div>
            ) : null}
            <div
              style={{
                position: "relative",
                width: 960,
                height: p.height,
                marginTop: i === 0 ? 40 : 0,
                borderRadius: 28,
                overflow: "hidden",
                background: C.surface,
                border: "3px solid #3A3A3A",
                opacity: interpolate(frame, [at, at + 10], [0, 1], clamp),
                scale: interpolate(frame, [at, at + 16], [0.94, 1], { ...clamp, easing: outExpo }),
              }}
            >
              <Img
                src={staticFile(p.src)}
                style={{
                  position: "absolute",
                  left: 0,
                  top: 0,
                  width: p.img[0],
                  height: p.img[1],
                  maxWidth: "none",
                  transformOrigin: "0 0",
                  transform: `translate(${tx}px, ${ty}px) scale(${s})`,
                }}
              />
              <div
                style={{
                  position: "absolute",
                  left: 20,
                  top: 20,
                  padding: "10px 22px",
                  borderRadius: 999,
                  background: C.orangeFill,
                  color: C.text,
                  fontFamily: BODY,
                  fontWeight: 700,
                  fontSize: 38,
                  boxShadow: "0 8px 24px rgba(0,0,0,0.5)",
                }}
              >
                {p.label}
              </div>
            </div>
          </React.Fragment>
        );
      })}
    </AbsoluteFill>
  );
};

export type ListProps = {
  title: string;
  items: { text: string; tag?: string }[];
  numbered?: boolean; // 1, 2, 3 instead of ticks
};

// Short statements that land one by one, each with a tick (or a number)
// and an optional tag on the right ("1–5", "Text").
export const ListScene: React.FC<ListProps> = ({ title, items, numbered }) => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ alignItems: "center", paddingTop: SAFE.top }}>
      <TextBlock title={title} />
      <div style={{ width: TEXT_W, alignSelf: "flex-start", marginLeft: SAFE.left, marginTop: 40 }}>
        {items.map((item, i) => {
          const at = 10 + i * 12;
          return (
            <div
              key={i}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 24,
                padding: "22px 26px",
                marginBottom: 18,
                borderRadius: 24,
                background: C.surface,
                border: "3px solid #3A3A3A",
                opacity: interpolate(frame, [at, at + 8], [0, 1], clamp),
                translate: interpolate(frame, [at, at + 14], ["40px 0px", "0px 0px"], { ...clamp, easing: outExpo }),
              }}
            >
              <div
                style={{
                  flex: "0 0 auto",
                  width: 60,
                  height: 60,
                  borderRadius: 999,
                  background: C.orangeFill,
                  color: C.text,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  fontFamily: HEAD,
                  fontWeight: 700,
                  fontSize: 32,
                }}
              >
                {numbered ? i + 1 : "✓"}
              </div>
              <div style={{ flex: 1, fontFamily: BODY, fontWeight: 600, fontSize: 42, lineHeight: 1.2, color: C.text }}>{item.text}</div>
              {item.tag ? (
                <div
                  style={{
                    flex: "0 0 auto",
                    padding: "6px 18px",
                    borderRadius: 999,
                    border: `2px solid ${C.muted}`,
                    color: C.muted,
                    fontFamily: BODY,
                    fontWeight: 600,
                    fontSize: 32,
                  }}
                >
                  {item.tag}
                </div>
              ) : null}
            </div>
          );
        })}
      </div>
    </AbsoluteFill>
  );
};

export type ConsentProps = { title: string; sub?: string; heading: string; disclosure: string; checkbox: string; button: string };

// The client's join step, drawn from the app's own strings (intl_*.arb:
// joinTrainerDisclosure, joinTrainerConsentCheckbox), so the wording is
// exactly what a client agrees to, in either language.
export const ConsentScene: React.FC<ConsentProps> = ({ title, sub, heading, disclosure, checkbox, button }) => {
  const frame = useCurrentFrame();
  const ticked = frame >= 40;
  return (
    <AbsoluteFill style={{ alignItems: "center", paddingTop: SAFE.top }}>
      <TextBlock title={title} sub={sub} />
      <div
        style={{
          width: 960,
          marginTop: 40,
          borderRadius: 32,
          background: C.surface,
          border: "3px solid #3A3A3A",
          padding: "26px 36px 30px",
          opacity: interpolate(frame, [0, 10], [0, 1], clamp),
        }}
      >
        <div style={{ fontFamily: HEAD, fontWeight: 700, fontSize: 40, color: C.text, marginBottom: 14 }}>{heading}</div>
        <div style={{ fontFamily: BODY, fontWeight: 500, fontSize: 26, lineHeight: 1.32, color: C.muted }}>{disclosure}</div>
        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 20,
            marginTop: 18,
            padding: "12px 16px",
            borderRadius: 18,
            border: `5px solid ${ticked ? C.orange : "transparent"}`,
            boxShadow: ticked ? "0 0 36px rgba(255,107,62,0.6)" : "none",
          }}
        >
          <div
            style={{
              flex: "0 0 auto",
              width: 52,
              height: 52,
              borderRadius: 10,
              border: `4px solid ${ticked ? C.orange : C.muted}`,
              background: ticked ? C.orange : "transparent",
              color: "#000",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              fontFamily: HEAD,
              fontWeight: 700,
              fontSize: 36,
              scale: interpolate(frame, [40, 46, 52], [1, 1.2, 1], clamp),
            }}
          >
            {ticked ? "✓" : ""}
          </div>
          <div style={{ fontFamily: BODY, fontWeight: 700, fontSize: 36, lineHeight: 1.25, color: C.text }}>{checkbox}</div>
        </div>
        <div
          style={{
            marginTop: 18,
            padding: "20px 0",
            borderRadius: 16,
            textAlign: "center",
            fontFamily: BODY,
            fontWeight: 700,
            fontSize: 40,
            color: ticked ? C.text : C.muted,
            background: ticked ? C.orangeFill : C.card,
          }}
        >
          {button}
        </div>
      </div>
    </AbsoluteFill>
  );
};
