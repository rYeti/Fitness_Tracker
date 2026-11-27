import { Composition, Folder } from "remotion";
import { Reel, reelFrames } from "./Reel";
import { REELS, type Lang } from "./reels";
import { FPS, fontsLoaded } from "./theme";

const LANGS: Lang[] = ["de", "en"];

export const RemotionRoot: React.FC = () => (
  <>
    {(["trainer", "trainee"] as const).map((audience) => (
      <Folder key={audience} name={audience === "trainer" ? "Trainers" : "Trainees"}>
        {REELS.filter((r) => r.audience === audience).flatMap((reel) =>
          LANGS.map((lang) => (
            <Composition
              key={`${reel.id}-${lang}`}
              id={`${reel.id}-${lang.toUpperCase()}`}
              component={Reel}
              defaultProps={{ reel, lang }}
              durationInFrames={reelFrames(reel)}
              fps={FPS}
              width={1080}
              height={1920}
              calculateMetadata={async () => {
                await fontsLoaded;
                return {};
              }}
            />
          )),
        )}
      </Folder>
    ))}
  </>
);
