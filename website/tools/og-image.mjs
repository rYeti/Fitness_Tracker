#!/usr/bin/env node
/**
 * Builds the link-preview images (og:image) from the page's own screenshots:
 * 1200 x 630, the size WhatsApp, LinkedIn, Slack and X crop to.
 *
 *   node website/tools/og-image.mjs
 *
 * Writes website/assets/og/<page>-<lang>.jpg. JPEG, not WebP: some link
 * scrapers still skip a WebP og:image. Rerun after recapturing the screenshots
 * or rewording a hero headline.
 */
import { chromium } from '/opt/node-tools/node_modules/playwright/index.mjs';
import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const site = join(dirname(fileURLToPath(import.meta.url)), '..');
const asset = (p) => pathToFileURL(join(site, 'assets', p)).href;

// The hero headline of each page, word for word.
const cards = [
  { out: 'console-en', shot: 'shots/en/light/checkin.webp', title: "Coach every client's training and nutrition from one screen", sub: 'Trainer Console' },
  { out: 'console-de', shot: 'shots/de/light/checkin.webp', title: 'Training und Ernährung aller Kunden auf einem Bildschirm', sub: 'Trainer-Konsole' },
  { out: 'app-en', shot: 'shots/en/light/client-app.webp', title: 'Training, calories and weight in one app', sub: 'Free, without ads' },
  { out: 'app-de', shot: 'shots/de/light/client-app.webp', title: 'Training, Kalorien und Gewicht in einer App', sub: 'Kostenlos, ohne Werbung' },
];

const html = ({ shot, title, sub }) => `<!doctype html><html><head><style>
@font-face { font-family: M; src: url("${asset('fonts/Montserrat-Bold.woff2')}"); }
@font-face { font-family: E; src: url("${asset('fonts/Exo2-Medium.woff2')}"); }
html, body { margin: 0; width: 1200px; height: 630px; background: #333; color: #f2f2f2; overflow: hidden; }
body { display: grid; grid-template-columns: 560px 1fr; align-items: center; gap: 48px; padding: 0 48px 0 64px; box-sizing: border-box; }
.brand { display: flex; align-items: center; gap: 12px; font: 28px M; }
.brand img { width: 48px; height: 48px; }
h1 { font: 48px/1.15 M; margin: 32px 0 24px; }
p { font: 28px E; color: #ff6b3e; margin: 0; }
.shot { justify-self: center; max-width: 100%; max-height: 534px; border-radius: 16px; box-shadow: 0 8px 32px rgb(0 0 0 / 0.5); }
</style></head><body>
<div><div class="brand"><img src="${asset('img/icon-128.png')}" alt="">ForgeForm</div><h1>${title}</h1><p>${sub}</p></div>
<img class="shot" src="${asset(shot)}" alt="">
</body></html>`;

mkdirSync(join(site, 'assets', 'og'), { recursive: true });
const tmp = mkdtempSync(join(tmpdir(), 'og-'));
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1200, height: 630 } });
for (const card of cards) {
  // A file:// page, not setContent: about:blank may not load file:// fonts and images.
  const file = join(tmp, `${card.out}.html`);
  writeFileSync(file, html(card));
  await page.goto(pathToFileURL(file).href, { waitUntil: 'load' });
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: join(site, 'assets', 'og', `${card.out}.jpg`), type: 'jpeg', quality: 85 });
}
await browser.close();
