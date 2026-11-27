// Renders every composition to out/<id>.mp4.
//   npm run render                  all reels
//   npm run render -- Gym-ScanIt    only ids containing the text
// REMOTION_BROWSER=/path/to/chrome uses an installed Chromium instead of
// letting Remotion download its own.
import { bundle } from "@remotion/bundler";
import { getCompositions, renderMedia } from "@remotion/renderer";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const filter = process.argv[2] ?? "";
const browserExecutable = process.env.REMOTION_BROWSER ?? null;
const serveUrl = await bundle({ entryPoint: join(root, "src/index.ts") });
for (const composition of await getCompositions(serveUrl, { browserExecutable })) {
  if (!composition.id.includes(filter)) continue;
  await renderMedia({ composition, serveUrl, codec: "h264", crf: 18, browserExecutable, outputLocation: join(root, "out", `${composition.id}.mp4`) });
  console.log("rendered", composition.id);
}
