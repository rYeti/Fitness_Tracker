import { loadFont } from "@remotion/fonts";
import { staticFile } from "remotion";

// Tokens from CLAUDE.md "Design tokens". White text sits on the darker
// fill, never on raw Forge Orange (contrast).
export const C = {
  orange: "#FF6B3E",
  orangeFill: "#B24B2B",
  bg: "#121212",
  surface: "#1E1E1E",
  card: "#2C2C2C",
  text: "#FFFFFF",
  muted: "#B8B8B8",
};

export const HEAD = "Montserrat";
export const BODY = "Exo2"; // no space: an unquoted "Exo 2" is invalid CSS

export const fontsLoaded = Promise.all([
  loadFont({ family: HEAD, url: staticFile("fonts/Montserrat-Bold.ttf"), weight: "700" }),
  loadFont({ family: BODY, url: staticFile("fonts/Exo2-Medium.ttf"), weight: "500" }),
  loadFont({ family: BODY, url: staticFile("fonts/Exo2-SemiBold.ttf"), weight: "600" }),
  loadFont({ family: BODY, url: staticFile("fonts/Exo2-Bold.ttf"), weight: "700" }),
]);

export const FPS = 30;
