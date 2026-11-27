// Copies the real screenshots, fonts and icon from the repo into public/,
// so the reels always show the current captures and git holds one copy.
import { cpSync, mkdirSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const repo = join(here, "../../..");
const pub = join(here, "../public");

const copy = (from, to) => {
  mkdirSync(dirname(to), { recursive: true });
  cpSync(from, to, { recursive: true });
};

for (const lang of ["en", "de"]) {
  copy(join(repo, "website/assets/shots", lang, "dark"), join(pub, "console", lang));
  copy(join(repo, "store/screenshots/out", lang), join(pub, "phone", lang));
}
const fonts = join(repo, "fittnes_tracker/assets/fonts");
for (const f of readdirSync(fonts).filter((f) => /^(Montserrat-Bold|Exo2-(Medium|SemiBold|Bold))\.ttf$/.test(f))) {
  copy(join(fonts, f), join(pub, "fonts", f));
}
copy(join(repo, "fittnes_tracker/assets/icon/app_icon.png"), join(pub, "icon.png"));
console.log("assets copied to public/");
