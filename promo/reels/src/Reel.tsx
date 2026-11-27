import React from "react";
import { AbsoluteFill } from "remotion";
import { linearTiming, TransitionSeries } from "@remotion/transitions";
import { fade } from "@remotion/transitions/fade";
import { slide } from "@remotion/transitions/slide";
import { Background, CtaScene, HookScene, ShotScene } from "./scenes";
import { CTA, type Lang, type ReelDef, sizeOf, srcOf } from "./reels";

export const TRANSITION = 8;

export const reelFrames = (reel: ReelDef) =>
  reel.scenes.reduce((sum, s) => sum + s.frames, 0) - TRANSITION * (reel.scenes.length - 1);

export const Reel: React.FC<{ reel: ReelDef; lang: Lang }> = ({ reel, lang }) => (
  <AbsoluteFill>
    <Background />
    <TransitionSeries>
      {reel.scenes.flatMap((s, i) => {
        const body =
          s.kind === "hook" ? (
            <HookScene kicker={s.kicker?.[lang]} text={s.text[lang]} strike={s.strike?.[lang]} />
          ) : s.kind === "shot" ? (
            <ShotScene
              src={srcOf(s.shot, lang)}
              img={sizeOf(s.shot, lang)}
              title={s.title[lang]}
              sub={s.sub?.[lang]}
              card={s.card}
              from={s.from}
              to={s.to}
              mark={s.mark}
              markAt={s.markAt}
            />
          ) : (
            <CtaScene {...CTA[s.audience][lang]} />
          );
        const seq = (
          <TransitionSeries.Sequence key={`s${i}`} name={s.kind} durationInFrames={s.frames}>
            {body}
          </TransitionSeries.Sequence>
        );
        if (i === 0) return [seq];
        const presentation = s.kind === "cta" ? fade() : slide({ direction: "from-right" });
        return [
          <TransitionSeries.Transition key={`t${i}`} presentation={presentation} timing={linearTiming({ durationInFrames: TRANSITION })} />,
          seq,
        ];
      })}
    </TransitionSeries>
  </AbsoluteFill>
);
