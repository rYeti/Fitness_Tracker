#!/usr/bin/env node
// Photographs the Play screenshots from the running app: the real Flutter web
// bundle in Chromium, signed in as seed-store.mjs's accounts, once in English
// and once in German. Writes out/<lang>/<shot>.png at 1080x2280.
//
// Two things the capture machine can't provide are stood in for, and nothing
// else: a camera (Chromium's fake camera shows a drawn product label with a
// scannable EAN-13) and Open Food Facts (unreachable here, so the barcode
// lookup is answered with typical skyr values and its search with no hits,
// leaving the app's own verified list).
//
// Prerequisites: README.md. Then: node capture.mjs [en|de] [shot,shot]
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync } from 'node:fs';
import { mkdir, rm } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ACCOUNTS } from './seed-store.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const require_ = createRequire(import.meta.url);
let chromium;
for (const c of [resolve(here, '../../e2e/node_modules/playwright'), 'playwright']) {
  try { ({ chromium } = require_(c)); break; } catch { /* next */ }
}
if (!chromium) { console.error('Playwright not found: run npm ci in e2e/.'); process.exit(1); }

const BASE = process.env.FORGE_WEB_URL ?? 'http://127.0.0.1:4173';
const VIEW = { width: 360, height: 760 }; // x3 = 1080x2280, a 19:9 phone
// The barcode scanner only runs when Flutter believes it is on a phone, and on
// the web it takes the platform from the user agent.
const ANDROID_UA = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';
const BARCODE = '2012345678903'; // a 2xx in-store number, so it names no real product

const LANGS = {
  en: { locale: 'en-US', search: 'chicken breast', weight: '82.5', product: 'Skyr, plain' },
  de: { locale: 'de-DE', search: 'Hähnchenbrust', weight: '82,5', product: 'Skyr natur' },
};
const arb = (lang) => JSON.parse(readFileSync(resolve(here, `../../fittnes_tracker/lib/l10n/intl_${lang}.arb`), 'utf8'));

async function settle(page, ms = 2500) {
  await page.waitForLoadState('networkidle').catch(() => {});
  await page.waitForTimeout(ms);
}

// Flutter's web semantics tree is what Playwright can see. With an Android user
// agent the engine uses its mobile enabler, which only accepts a tap within a
// pixel of the placeholder's centre, and the placeholder covers the viewport.
async function boot(page, path = '/') {
  await page.goto(BASE + path);
  await page.locator('flt-semantics-placeholder').waitFor({ state: 'attached', timeout: 120_000 });
  await page.waitForTimeout(1500);
  await page.mouse.click(VIEW.width / 2, VIEW.height / 2);
  await page.locator('flt-semantics[role], flt-semantics[aria-label]').first()
    .waitFor({ state: 'attached', timeout: 30_000 });
  await settle(page, 4000);
}

// The first keystroke after focusing a Flutter field is sometimes dropped, so type until it holds the value.
async function typeReliably(field, value) {
  for (let attempt = 1; ; attempt++) {
    await field.click();
    await field.press('ControlOrMeta+a');
    await field.press('Delete');
    await field.pressSequentially(value, { delay: 30 });
    if ((await field.inputValue()) === value) return;
    if (attempt === 4) throw new Error(`a field would not take "${value}"`);
  }
}

async function signIn(page, t, account) {
  await boot(page);
  await typeReliably(page.getByLabel(t.username).first(), account.username);
  await typeReliably(page.getByLabel(t.password).first(), account.password);
  await page.waitForTimeout(800); // Flutter must take the text before the tap
  // The button detaches while the request runs, so only a signed-in screen proves
  // it worked. A 429 (auth allows five a minute) waits the window out.
  const later = page.getByRole('button', { name: t.profileSetupSkip });
  const signedIn = later.or(page.getByRole('tablist')).first();
  for (let attempt = 1; ; attempt++) {
    const answer = page.waitForResponse((r) => r.url().endsWith('/api/auth/login'), { timeout: 20_000 }).catch(() => null);
    await page.getByRole('button', { name: t.login, exact: true }).click();
    const status = (await answer)?.status();
    if (status === 200 && await signedIn.waitFor({ state: 'attached', timeout: 30_000 }).then(() => true, () => false)) break;
    if (attempt === 3) throw new Error(`sign-in failed (last status ${status})`);
    console.log(`  sign-in answered ${status}; waiting a minute`);
    await page.waitForTimeout(61_000);
  }
  if (await later.count()) await later.first().click();
  await settle(page, 12_000); // the first pull fills the device database
}

const tab = (page, name) => page.getByRole('tab', { name, exact: true }).first();

// At deviceScaleFactor 3 a wheel delta moves the content a ninth of it (measured:
// 900 moved 100 CSS px), so dy is in CSS pixels and scaled here.
async function scroll(page, dy) {
  await page.mouse.move(VIEW.width / 2, VIEW.height / 2);
  await page.mouse.wheel(0, dy * 9);
  await page.waitForTimeout(1500);
}

// Material shows a tooltip where the pointer rests; park it on the left edge.
async function unhover(page) {
  await page.mouse.move(1, VIEW.height / 2);
  await page.waitForTimeout(900);
}

async function openAddFood(page, t) {
  await tab(page, t.food).click();
  await settle(page);
  await page.getByRole('button', { name: t.addFoodToCategory.replace('{category}', t.mealBreakfast) }).first().click();
  await settle(page);
}

const SHOTS = [
  { file: 'plan', async run(page, t) {
    await tab(page, t.navGymShort).click();
    await settle(page);
    // The date header is the calendar's toggle; its left end is clear of the day buttons.
    const box = await page.getByRole('button', { name: t.previousDay }).first().boundingBox();
    await page.mouse.click(40, box.y + box.height / 2);
    await settle(page);
  } },
  { file: 'diary', async run(page, t) {
    await tab(page, t.food).click();
    await settle(page);
    await scroll(page, 60); // the day's total at the top, the first meal in view
  } },
  { file: 'search', async run(page, t, lang) {
    await openAddFood(page, t);
    const field = page.getByLabel(t.searchForFood).first();
    await field.click();
    await field.pressSequentially(LANGS[lang].search, { delay: 40 });
    await page.keyboard.press('Enter');
    await settle(page, 4000);
  } },
  { file: 'scanner', also: 'scanned', async run(page, t, lang, lookups) {
    await openAddFood(page, t);
    await page.getByRole('button', { name: t.scanBarcode }).first().click();
    // The reader decodes the fake camera's label and asks Open Food Facts, which
    // is held until the viewfinder has been photographed.
    for (let i = 0; i < 40 && !lookups.length; i++) await page.waitForTimeout(500);
    if (!lookups.length) throw new Error('the barcode was never decoded');
    await page.waitForTimeout(1200);
  },
  async then(page, lookups, lang) {
    const route = lookups.shift();
    await route.fulfill({ status: 200, headers: CORS, json: product(LANGS[lang].product) });
    await settle(page, 3000);
  } },
  { file: 'weight', path: '/weight-tracking' },
  { file: 'progress', async run(page, t) {
    await tab(page, t.progress).click();
    await settle(page);
    await page.getByRole('tab', { name: t.nutrition, exact: true }).first().click();
    await settle(page);
    await scroll(page, 330); // past the range picker, to the summary and the trend
  } },
  { file: 'library', async run(page, t) {
    await tab(page, t.navGymShort).click();
    await settle(page);
    // In the tree but not hit-testable, so a normal click times out.
    await page.getByRole('button', { name: t.manageExercises }).first().evaluate((el) => el.click());
    await settle(page, 3500);
    await tab(page, t.muscleGroupChest).click();
    await settle(page);
  } },
  // Last: leaving it open makes every later start ask "Resume workout?".
  { file: 'workout', async run(page, t, lang) {
    await tab(page, t.navGymShort).click();
    await settle(page);
    await page.getByRole('button', { name: t.startWorkout }).first().click();
    await settle(page, 3000);
    const boxes = page.getByRole('textbox');
    await typeReliably(boxes.nth(0), LANGS[lang].weight);
    await typeReliably(boxes.nth(1), '8');
    // Tap the exercise card to drop the caret out of the reps field.
    await page.mouse.click(VIEW.width / 2, 200);
    await page.waitForTimeout(800);
  } },
];

const CORS = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*', 'Access-Control-Allow-Methods': 'GET, OPTIONS' };
const product = (name) => ({
  status: 1, code: BARCODE,
  product: {
    product_name: name, quantity: '500 g', serving_size: '150 g', serving_quantity: 150, serving_quantity_unit: 'g',
    nutriments: { 'energy-kcal': 64, 'energy-kcal_100g': 64, proteins_100g: 10.3, carbohydrates_100g: 3.2,
      sugars_100g: 3.2, fat_100g: 0.8, 'saturated-fat_100g': 0.5, salt_100g: 0.1, fiber_100g: 0 },
  },
});

/** One frame for Chromium's fake camera: a product label with the barcode, as Y4M (4:2:0). */
async function writeCamera(browser, file) {
  const page = await browser.newPage();
  const b64 = await page.evaluate((digits) => {
    const W = 720, H = 1280;
    const c = Object.assign(document.createElement('canvas'), { width: W, height: H });
    const g = c.getContext('2d');
    const bg = g.createLinearGradient(0, 0, W, H);
    bg.addColorStop(0, '#4a3b32'); bg.addColorStop(1, '#1e1814');
    g.fillStyle = bg; g.fillRect(0, 0, W, H);
    g.save(); g.translate(W / 2, H / 2); g.rotate(-0.035);
    g.shadowColor = 'rgba(0,0,0,.55)'; g.shadowBlur = 40; g.shadowOffsetY = 18;
    g.fillStyle = '#f4f1ea'; g.beginPath(); g.roundRect(-270, -380, 540, 760, 36); g.fill();
    g.shadowColor = 'transparent';
    g.fillStyle = '#1d3557'; g.textAlign = 'center';
    g.font = 'bold 120px sans-serif'; g.fillText('SKYR', 0, -230);
    g.font = '40px sans-serif'; g.fillText('500 g', 0, -165);
    // EAN-13: L/G codes for the left half (parity from the first digit), R codes for the right.
    const L = ['0001101', '0011001', '0010011', '0111101', '0100011', '0110001', '0101111', '0111011', '0110111', '0001011'];
    const R = L.map((p) => [...p].map((b) => (b === '0' ? '1' : '0')).join(''));
    const G = R.map((p) => [...p].reverse().join(''));
    const parity = ['LLLLLL', 'LLGLGG', 'LLGGLG', 'LLGGGL', 'LGLLGG', 'LGGLLG', 'LGGGLL', 'LGLGLG', 'LGLGGL', 'LGGLGL'][+digits[0]];
    let bits = '101';
    for (let i = 1; i <= 6; i++) bits += (parity[i - 1] === 'L' ? L : G)[+digits[i]];
    bits += '01010';
    for (let i = 7; i <= 12; i++) bits += R[+digits[i]];
    bits += '101';
    // Centred on the frame: the scanner's window is a strip across the middle of the screen.
    const m = 4, x0 = -(bits.length * m) / 2, y0 = -85;
    g.fillStyle = '#111';
    [...bits].forEach((b, i) => { if (b === '1') g.fillRect(x0 + i * m, y0, m, 170); });
    g.font = '36px monospace'; g.fillText(digits, 0, y0 + 215);
    g.restore();
    // RGB -> YCbCr (JPEG full range), chroma averaged over 2x2 blocks.
    const px = g.getImageData(0, 0, W, H).data;
    const out = new Uint8Array(W * H * 1.5);
    for (let i = 0; i < W * H; i++) out[i] = 0.299 * px[i * 4] + 0.587 * px[i * 4 + 1] + 0.114 * px[i * 4 + 2];
    for (let y = 0; y < H; y += 2) for (let x = 0; x < W; x += 2) {
      let r = 0, gg = 0, b = 0;
      for (const [dx, dy] of [[0, 0], [1, 0], [0, 1], [1, 1]]) {
        const k = ((y + dy) * W + x + dx) * 4; r += px[k]; gg += px[k + 1]; b += px[k + 2];
      }
      r /= 4; gg /= 4; b /= 4;
      const j = (y / 2) * (W / 2) + x / 2;
      out[W * H + j] = 128 - 0.168736 * r - 0.331264 * gg + 0.5 * b;
      out[W * H * 1.25 + j] = 128 + 0.5 * r - 0.418688 * gg - 0.081312 * b;
    }
    let s = '';
    for (let i = 0; i < out.length; i += 0x8000) s += String.fromCharCode(...out.subarray(i, i + 0x8000));
    return btoa(s);
  }, BARCODE);
  await page.close();
  writeFileSync(file, Buffer.concat([Buffer.from('YUV4MPEG2 W720 H1280 F30:1 Ip A1:1 C420jpeg\nFRAME\n'), Buffer.from(b64, 'base64')]));
}

const [only, shotList] = process.argv.slice(2); // e.g. node capture.mjs de plan,diary
const onlyShots = shotList?.split(',');
const camera = resolve(here, 'out', '.camera.y4m');
await mkdir(resolve(here, 'out'), { recursive: true });
{
  const b = await chromium.launch();
  await writeCamera(b, camera);
  await b.close();
}
const browser = await chromium.launch({ args: [
  '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', `--use-file-for-fake-video-capture=${camera}`,
] });

let missed = 0;
for (const [lang, settings] of Object.entries(LANGS)) {
  if (only && only !== lang) continue;
  const t = arb(lang);
  const outDir = resolve(here, 'out', lang);
  if (!onlyShots) await rm(outDir, { recursive: true, force: true });
  await mkdir(outDir, { recursive: true });
  const context = await browser.newContext({
    viewport: VIEW, deviceScaleFactor: 3, locale: settings.locale, timezoneId: 'Europe/Berlin',
    colorScheme: 'dark', userAgent: ANDROID_UA,
  });
  await context.grantPermissions(['camera'], { origin: BASE });
  const lookups = [];
  await context.route(/openfoodfacts\.org/, (route) => {
    const req = route.request();
    if (req.method() === 'OPTIONS') return route.fulfill({ status: 204, headers: CORS });
    if (req.url().includes('/api/v0/product/')) { lookups.push(route); return undefined; }
    return route.fulfill({ status: 200, headers: CORS, json: { count: 0, products: [], hits: [] } });
  });

  const first = await context.newPage();
  await signIn(first, t, ACCOUNTS[lang]);
  await first.close();

  // A fresh page per shot: nothing has to be backed out of, and the session persists.
  for (const shot of SHOTS) {
    if (onlyShots && !onlyShots.includes(shot.file)) continue;
    const page = await context.newPage();
    page.on('pageerror', (e) => { if (!String(e).includes('jsdelivr')) console.log(`  [pageerror] ${String(e).slice(0, 160)}`); });
    try {
      await boot(page, shot.path);
      if (shot.run) await shot.run(page, t, lang, lookups);
      await unhover(page);
      await page.screenshot({ path: resolve(outDir, `${shot.file}.png`) });
      console.log(`  ok   ${lang}/${shot.file}.png`);
      if (shot.then) {
        await shot.then(page, lookups, lang);
        await unhover(page);
        await page.screenshot({ path: resolve(outDir, `${shot.also}.png`) });
        console.log(`  ok   ${lang}/${shot.also}.png`);
      }
    } catch (err) {
      missed++;
      console.log(`  MISS ${lang}/${shot.file}.png: ${String(err).split('\n')[0]}`);
      await page.screenshot({ path: resolve(outDir, `MISS-${shot.file}.png`) }).catch(() => {});
    }
    await page.close();
  }
  await context.close();
}
await browser.close();
if (missed) { console.error(`${missed} shot(s) missed`); process.exit(1); }
