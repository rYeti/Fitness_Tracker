#!/usr/bin/env node
/**
 * Captures the website's product screenshots from the real Trainer Console and
 * trainee app, running against the local API seeded by demo-seed.mjs, in both
 * languages and both themes. See website/tools/README.md for the whole setup.
 *
 *   node website/tools/capture.mjs [--api http://127.0.0.1:5080] [--only en-light]
 *
 * Writes website/assets/shots/<lang>/<theme>/<name>.webp. The theme is each
 * account's own synced setting (the apps do not follow the browser's), so a
 * pass sets it through the API before signing in.
 */
import { mkdirSync, rmSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { boot, signIn, settle, nav, profile, setDeviceTheme, PASSWORD } from './console.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const flag = (name, fallback) => (args.includes(name) ? args[args.indexOf(name) + 1] : fallback);
const API = flag('--api', 'http://127.0.0.1:5080');
const ONLY = flag('--only', null);
const OUT = join(here, '..', 'assets', 'shots');
const SCRATCH = join(here, '.capture-tmp');

async function call(path, { method = 'GET', body, token } = {}) {
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(API + path, {
      method,
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (res.status === 429 && attempt < 8) { await new Promise((r) => setTimeout(r, 15_000)); continue; }
    const text = await res.text();
    if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 200)}`);
    return text ? JSON.parse(text) : null;
  }
}

/** Sets an account's synced theme, keeping the rest of its settings. */
async function setTheme(username, themeMode) {
  const { token } = await call('/api/auth/login', { method: 'POST', body: { username, password: PASSWORD } });
  const current = (await call('/api/UserSettings', { token }).catch(() => null)) ?? {};
  await call('/api/UserSettings', {
    method: 'PUT', token,
    body: {
      dailyCalorieGoal: current.dailyCalorieGoal ?? 2200, themeMode,
      name: current.name ?? username.split('.')[0], age: current.age ?? 36, heightCm: current.heightCm ?? 170,
      sex: current.sex ?? 'female', activityLevel: current.activityLevel ?? 2, goalType: current.goalType ?? 2,
      startingWeight: current.startingWeight ?? 64, goalWeight: current.goalWeight ?? 62,
    },
  });
}

/**
 * The part of each capture the page shows, in device pixels (the captures are
 * at 2x). The desktop screens drop the sidebar except on the dashboard, where
 * it is what says "this is the console"; the Client Detail captures keep their
 * app bar. Every crop ends in the gap between two cards, never through one:
 * Session Review after its first exercise, Programmes after the day's details
 * (German labels make that card taller, hence one box per language), the chat
 * at the thread and its composer, Lena's app at the card with her targets.
 * Null keeps the whole frame.
 */
const CROPS = {
  'checkin': [0, 0, 1440, 1440],
  'client-trends': [0, 890, 1440, 1775],
  'dashboard': null,
  'session-review': [480, 0, 2560, 1166],
  'nutrition': [480, 0, 2560, 1230],
  'chat': [1148, 964, 1972, 1533],
  'programmes': { en: [480, 0, 2560, 1148], de: [480, 0, 2560, 1232] },
  'client-app': [0, 0, 780, 626],
};
const cropFor = (name, lang) => (CROPS[name] && !Array.isArray(CROPS[name]) ? CROPS[name][lang] : CROPS[name]);

/** PNG from Playwright to a cropped WebP, a quarter of the size for the same pixels. */
function toWebp(png, webp, crop) {
  mkdirSync(dirname(webp), { recursive: true });
  execFileSync('python3', ['-I', '-c',
    'import sys, json; from PIL import Image; im = Image.open(sys.argv[1]); box = json.loads(sys.argv[3]); '
    + '(im.crop(tuple(box)) if box else im).save(sys.argv[2], "WEBP", quality=82, method=6)',
    png, webp, JSON.stringify(crop)]);
}

rmSync(SCRATCH, { recursive: true, force: true });
mkdirSync(SCRATCH, { recursive: true });

async function shot(page, lang, theme, name) {
  const png = join(SCRATCH, `${lang}-${theme}-${name}.png`);
  await page.screenshot({ path: png });
  toWebp(png, join(OUT, lang, theme, `${name}.webp`), cropFor(name, lang));
  console.log(`  ${lang}/${theme}/${name}`);
}

/** Scrolls the Flutter view under the pointer; the canvas has no DOM scroll of its own. */
async function wheel(page, dy, at = { x: 0.6, y: 0.6 }) {
  const v = page.viewportSize();
  await page.mouse.move(v.width * at.x, v.height * at.y);
  await page.mouse.wheel(0, dy);
  await settle(page, 1200);
}

const L = {
  en: { messages: /^Messages/, nutrition: /^Nutrition/, review: /^Session Review/, programmes: /^Programmes/, profile: 'Profile' },
  de: { messages: /^Nachrichten/, nutrition: /^Ernährung/, review: /^Trainingsrückblick/, programmes: /^Programme/, profile: 'Profil' },
};

for (const lang of ['en', 'de']) {
  for (const theme of ['light', 'dark']) {
    if (ONLY && ONLY !== `${lang}-${theme}`) continue;
    console.log(`${lang} ${theme}`);
    const locale = lang === 'de' ? 'de-DE' : 'en-GB';
    await setTheme('nina.brandt', theme);
    await setTheme('lena.hoffmann', theme);

    // The console, on Nina's own browser profile (chat.mjs sent from it).
    {
      const ctx = await profile('nina.brandt', { viewport: { width: 720, height: 980 }, locale });
      const page = ctx.pages()[0] ?? await ctx.newPage();
      await boot(page);
      await signIn(page, 'nina.brandt');
      await settle(page, 6000);
      // The console takes its theme from the device's settings and has no
      // switch of its own, so set it in "My training" and start the console again.
      await page.getByRole('button', { name: /^(My training|Mein Training|Switch to my training|Zu meinem Training wechseln)$/ }).first().click();
      await settle(page, 6000);
      await setDeviceTheme(page, theme);
      await boot(page);
      await settle(page, 6000);

      // The check-in, as Client Detail shows it, at a width where the card reads as a card.
      await page.getByRole('button', { name: /Lena Hoffmann/ }).or(page.getByRole('progressbar', { name: /Lena Hoffmann/ })).first().click();
      await settle(page, 4500);
      await shot(page, lang, theme, 'checkin');
      await wheel(page, 1100);
      await shot(page, lang, theme, 'client-trends');

      // The desktop console: roster, session review, nutrition, chat, programmes.
      await page.setViewportSize({ width: 1280, height: 800 });
      await boot(page);
      await settle(page, 5000);
      await shot(page, lang, theme, 'dashboard');
      for (const [key, name] of [['review', 'session-review'], ['nutrition', 'nutrition'], ['messages', 'chat'], ['programmes', 'programmes']]) {
        await nav(page, L[lang][key]).click();
        await settle(page, 3500);
        if (key === 'review') {
          // The session with Lena's note on the bench press.
          await page.getByRole('button', { name: /^Upper A/ }).first().click();
          await settle(page, 2500);
        }
        if (key === 'messages') {
          await page.getByRole('button', { name: /Lena Hoffmann/ }).first().click();
          await settle(page, 3000);
        }
        await shot(page, lang, theme, name);
      }
      await ctx.close();
    }

    // The client's side: her dashboard, with the targets her coach set.
    {
      const ctx = await profile('lena.hoffmann', { viewport: { width: 390, height: 844 }, locale });
      const page = ctx.pages()[0] ?? await ctx.newPage();
      await boot(page);
      await signIn(page, 'lena.hoffmann');
      await settle(page, 6000);
      await setDeviceTheme(page, theme);
      await boot(page);
      await settle(page, 9000);
      await shot(page, lang, theme, 'client-app');
      await ctx.close();
    }
  }
}
rmSync(SCRATCH, { recursive: true, force: true });
console.log('Done.');
