#!/usr/bin/env node
// Frames capture.mjs's photographs as Play listing artwork:
//   out/play/<lang>/01-plan.png ... 08-library.png   1080x1920, upload these
//   out/play/<lang>/feature-graphic.png              1024x500
// Nothing here redraws the app: every phone screen is a capture, unscaled in
// content. If a frame disagrees with the app, recapture; never edit the markup.
import { createRequire } from 'node:module';
import { existsSync, readFileSync } from 'node:fs';
import { mkdir, rm } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const require_ = createRequire(import.meta.url);
let chromium;
for (const c of [resolve(here, '../../e2e/node_modules/playwright'), 'playwright']) {
  try { ({ chromium } = require_(c)); break; } catch { /* next */ }
}
if (!chromium) { console.error('Playwright not found: run npm ci in e2e/.'); process.exit(1); }

// Store order: the first two carry the listing in search results, so they are
// the training plan and the barcode scanner. No calls to action, rankings or
// prices on the artwork (Play's preview-asset rules).
const FRAMES = {
  en: [
    ['plan', 'Training plan', 'Your plan,<em>day by day.</em>', 'Build your split once. Every session lands on your calendar.'],
    ['scanner', 'Barcode scanner', 'Scan the barcode.<em>Macros are in.</em>', 'Point the camera at the pack, check the portion, done.'],
    ['workout', 'Workout log', 'Log every set.<em>Beat last time.</em>', 'Weight and reps in seconds, your last session right above.'],
    ['diary', 'Food diary', 'Calories and macros<em>at a glance.</em>', 'Breakfast to snacks, against a goal you set.'],
    ['search', 'Verified foods', '7,140 foods,<em>verified.</em>', 'Nutrient values from the German Federal Food Key (BLS).'],
    ['progress', 'Progress', 'See the trend,<em>not just today.</em>', 'Average calories, days on target, your calorie curve.'],
    ['weight', 'Weight', 'Weigh in.<em>Watch the line.</em>', 'Every weigh-in and your goal in one chart.'],
    ['library', 'Exercises', '873 exercises.<em>Already in.</em>', 'Each with instructions, plus any you add yourself.'],
  ],
  de: [
    ['plan', 'Trainingsplan', 'Dein Plan,<em>Tag für Tag.</em>', 'Split einmal anlegen, jede Einheit landet im Kalender.'],
    ['scanner', 'Barcode-Scanner', 'Barcode scannen.<em>Makros sind drin.</em>', 'Kamera auf die Packung, Portion prüfen, fertig.'],
    ['workout', 'Trainingslog', 'Jeden Satz loggen.<em>Letztes Mal schlagen.</em>', 'Gewicht und Wiederholungen in Sekunden, das letzte Training im Blick.'],
    ['diary', 'Ernährungstagebuch', 'Kalorien und Makros<em>auf einen Blick.</em>', 'Vom Frühstück bis zum Snack, gemessen an deinem Ziel.'],
    ['search', 'Geprüfte Lebensmittel', '7.140 Lebensmittel,<em>verifiziert.</em>', 'Nährwerte aus dem Bundeslebensmittelschlüssel (BLS).'],
    ['progress', 'Fortschritt', 'Den Trend sehen,<em>nicht nur heute.</em>', 'Kalorienschnitt, Tage im Ziel, deine Kalorienkurve.'],
    ['weight', 'Gewicht', 'Wiegen.<em>Die Kurve zeigt’s.</em>', 'Alle Messungen und dein Ziel in einem Diagramm.'],
    ['library', 'Übungen', '873 Übungen.<em>Schon drin.</em>', 'Jede mit Anleitung, dazu deine eigenen.'],
  ],
};
const FEATURE = {
  en: ['Training plan and food diary.<em> One app.</em>', 'Barcode scanner · 7,140 verified foods · works offline'],
  de: ['Trainingsplan und Kalorienzähler.<em> Eine App.</em>', 'Barcode-Scanner · 7.140 geprüfte Lebensmittel · offline nutzbar'],
};

const FONTS = resolve(here, '../../fittnes_tracker/assets/fonts');
const font = (family, file, weight) => `@font-face{font-family:${family};font-weight:${weight};` +
  `src:url(data:font/ttf;base64,${readFileSync(resolve(FONTS, file)).toString('base64')})}`;
const FACES = font('M', 'Montserrat-Bold.ttf', 700) + font('E', 'Exo2-Regular.ttf', 400) + font('E', 'Exo2-Bold.ttf', 700);
const ICON = pathToFileURL(resolve(here, '../../fittnes_tracker/assets/icon/app_icon.png')).href;

const BACKDROP = `background:radial-gradient(120% 50% at 50% 0%,#7a3418 0%,rgba(122,52,24,0) 62%),
  linear-gradient(178deg,#241a15 0%,#181410 45%,#0d0b0a 100%);`;

// 1080x1920. The phone keeps the capture's 1080x2280 shape at 652 px wide, so the
// whole screen shows, nav bar included, under a caption of up to two lines.
const frameHtml = ([, eyebrow, head, sub], shot) => `<!doctype html><meta charset="utf-8"><style>${FACES}
*{margin:0;padding:0;box-sizing:border-box}
body{width:1080px;height:1920px;overflow:hidden;font-family:E,sans-serif;color:#fff;${BACKDROP}position:relative}
body::before{content:'';position:absolute;inset:0 0 auto 0;height:8px;background:linear-gradient(90deg,#FF6B3E,#ffb08e 55%,#FF6B3E)}
.cap{padding:92px 72px 0;text-align:center}
.eyebrow{font-weight:700;font-size:30px;letter-spacing:.28em;text-transform:uppercase;color:#FF6B3E;margin-bottom:22px}
h1{font-family:M;font-size:74px;line-height:1.1;letter-spacing:-.01em}
h1 em{display:block;font-style:normal;color:#FF6B3E}
.sub{margin:22px auto 0;font-size:34px;line-height:1.35;color:rgba(255,255,255,.74);max-width:880px}
.phone{position:absolute;left:50%;top:500px;transform:translateX(-50%);width:680px;padding:14px;border-radius:66px;
  background:linear-gradient(160deg,#4a4a4a,#1c1c1c);box-shadow:0 30px 90px rgba(0,0,0,.7),0 0 0 2px rgba(255,255,255,.07)}
.phone img{display:block;width:652px;height:1376px;border-radius:52px}
</style><div class="cap"><div class="eyebrow">${eyebrow}</div><h1>${head}</h1><p class="sub">${sub}</p></div>
<div class="phone"><img src="${shot}"></div>`;

const featureHtml = ([head, sub], shot) => `<!doctype html><meta charset="utf-8"><style>${FACES}
*{margin:0;padding:0;box-sizing:border-box}
body{width:1024px;height:500px;overflow:hidden;font-family:E,sans-serif;color:#fff;position:relative;
  background:radial-gradient(90% 130% at 80% 50%,#7a3418 0%,rgba(122,52,24,0) 62%),linear-gradient(100deg,#141110 0%,#1d1714 55%,#0d0b0a 100%)}
body::before{content:'';position:absolute;inset:0 0 auto 0;height:8px;background:linear-gradient(90deg,#FF6B3E,#ffb08e 55%,#FF6B3E)}
.copy{position:absolute;left:64px;top:50%;transform:translateY(-50%);width:600px}
.brand{display:flex;align-items:center;gap:20px;margin-bottom:28px}
.brand img{width:84px;height:84px;border-radius:20px}
.brand span{font-family:M;font-size:46px}
h1{font-family:M;font-size:40px;line-height:1.18}
h1 em{font-style:normal;color:#FF6B3E}
.sub{margin-top:18px;font-size:22px;color:rgba(255,255,255,.72)}
.shot{position:absolute;right:-40px;top:50%;width:300px;transform:translateY(-50%) rotate(-7deg);
  padding:8px;border-radius:36px;background:#2a2a2a;box-shadow:0 24px 70px rgba(0,0,0,.75)}
.shot img{display:block;width:284px;border-radius:29px}
</style><div class="copy"><div class="brand"><img src="${ICON}"><span>ForgeForm</span></div>
<h1>${head}</h1><p class="sub">${sub}</p></div><div class="shot"><img src="${shot}"></div>`;

async function render(page, html, file, size) {
  await page.setViewportSize(size);
  await page.setContent(html, { waitUntil: 'load' });
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: file }); // opaque page: RGB, no alpha, as Play requires
}

const browser = await chromium.launch();
const context = await browser.newContext({ deviceScaleFactor: 1 });
const page = await context.newPage();
// setContent pages are about:blank; file:// images need a file:// document to load.
await page.goto(pathToFileURL(resolve(here, 'compose.mjs')).href);
const playDir = resolve(here, 'out', 'play');
let missed = 0;
for (const [lang, frames] of Object.entries(FRAMES)) {
  const outDir = resolve(playDir, lang);
  await rm(outDir, { recursive: true, force: true });
  await mkdir(outDir, { recursive: true });
  for (const [i, frame] of frames.entries()) {
    const shot = resolve(here, 'out', lang, `${frame[0]}.png`);
    if (!existsSync(shot)) { missed++; console.log(`  MISS ${lang}/${frame[0]}: run capture.mjs first`); continue; }
    const name = `${String(i + 1).padStart(2, '0')}-${frame[0]}.png`;
    await render(page, frameHtml(frame, pathToFileURL(shot).href), resolve(outDir, name), { width: 1080, height: 1920 });
    console.log(`  ok   play/${lang}/${name}`);
  }
  const plan = resolve(here, 'out', lang, 'plan.png');
  if (existsSync(plan)) {
    await render(page, featureHtml(FEATURE[lang], pathToFileURL(plan).href), resolve(outDir, 'feature-graphic.png'), { width: 1024, height: 500 });
    console.log(`  ok   play/${lang}/feature-graphic.png`);
  }
}
await browser.close();
if (missed) process.exit(1);
