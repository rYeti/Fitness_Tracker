#!/usr/bin/env node
/**
 * Photographs the real app for the marketing videos: the Flutter web bundle in
 * Chromium, signed in to seed-trainer.mjs's accounts. Nothing on screen is drawn
 * or edited; if a frame disagrees with the app, recapture it.
 *
 *   console-desktop  Nina's Trainer Console at 1440x900 (x3, so close-up crops stay sharp)
 *   console-mobile   the same console at 390x844 (x3)
 *   trainee          Sophie's phone app at 360x760 (x3): food details and the exercise library
 *   client           Sophie's phone app at 360x760 (x3), a coached client
 *
 * Writes ../public/marketing/screenshots/<lang>/<group>/<shot>.png. German first (LANG=de, the
 * default): the browser's locale picks the app's language, and every control is found by its
 * label in that language, read from the app's own ARB files. The seed must be in the same language.
 * Prerequisites: ../README.md (local API with the seed, bundle served on :4173).
 * Usage: [LANG=de|en] node capture.mjs [group[,group]] [shot,shot]   DUMP=1 prints each screen's labels.
 */
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { mkdir } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { TRAINER } from './seed-trainer.mjs';

const here = dirname(fileURLToPath(import.meta.url));
// CommonJS resolution, so a globally installed Playwright (NODE_PATH) or e2e/'s copy both work.
const { chromium } = createRequire(import.meta.url)('playwright');
const LANG = process.env.LANG === 'en' ? 'en' : 'de'; // a shell's LANG is e.g. "C.UTF-8": anything but en means German
const OUT = resolve(here, '../public/marketing/screenshots', LANG);
const ARB = JSON.parse(readFileSync(resolve(here, `../../fittnes_tracker/lib/l10n/intl_${LANG}.arb`), 'utf8'));
const t = (key) => { if (!ARB[key]) throw new Error(`no ${key} in intl_${LANG}.arb`); return ARB[key]; };
const BASE = process.env.FORGE_WEB_URL ?? 'http://127.0.0.1:4173';
const CLIENT = { username: 'sophie.keller', password: TRAINER.password };
const ANDROID_UA = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

const settle = async (page, ms = 2500) => { await page.waitForLoadState('networkidle').catch(() => {}); await page.waitForTimeout(ms); };

async function boot(page, view, mobile) {
  await page.goto(BASE + '/');
  await page.locator('flt-semantics-placeholder').waitFor({ state: 'attached', timeout: 120_000 });
  await page.waitForTimeout(1500);
  // The mobile enabler (Android UA) only takes a tap at the placeholder's centre; the desktop one takes a click.
  if (mobile) await page.mouse.click(view.width / 2, view.height / 2);
  else await page.evaluate(() => document.querySelector('flt-semantics-placeholder').click());
  await page.locator('flt-semantics[role], flt-semantics[aria-label]').first().waitFor({ state: 'attached', timeout: 30_000 });
  await settle(page, 3000);
}

// The first keystroke after focusing a Flutter field is sometimes dropped (store/screenshots/README.md).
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

async function signIn(page, view, account, mobile) {
  await boot(page, view, mobile);
  await typeReliably(page.getByLabel(t('username')).first(), account.username);
  await typeReliably(page.getByLabel(t('password')).first(), account.password);
  await page.waitForTimeout(800);
  for (let attempt = 1; ; attempt++) {
    const answer = page.waitForResponse((r) => r.url().endsWith('/api/auth/login'), { timeout: 20_000 }).catch(() => null);
    await press(page, page.getByRole('button', { name: t('login'), exact: true }));
    const status = (await answer)?.status();
    if (status === 200) break;
    if (attempt === 3) throw new Error(`sign-in failed (last status ${status})`);
    console.log(`  sign-in answered ${status}; waiting a minute`); // auth allows five a minute
    await page.waitForTimeout(61_000);
  }
  await settle(page, 12_000); // the first pull fills the device database
  const later = page.getByRole('button', { name: t('profileSetupSkip') });
  if (await later.count()) { await press(page, later.first()); await settle(page); }
}

// A click at the node's centre: some Flutter nodes are in the tree but not hit-testable by locator.click.
async function press(page, locator) {
  await locator.waitFor({ state: 'attached', timeout: 20_000 });
  const box = await locator.boundingBox();
  if (box) await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  else await locator.dispatchEvent('click');
}
const button = (page, name, exact = false) => page.getByRole('button', { name, exact }).first();
// A bottom tab of the phone layout; its label can carry a badge count ("4 Mehr"), so match by containing.
const mtab = async (page, name, ms = 3000) => { await press(page, page.getByRole('tab', { name: new RegExp(name) }).first()); await settle(page, ms); };
const tap = async (page, name, exact = false, ms = 3000) => { await press(page, button(page, name, exact)); await settle(page, ms); };
const tab = async (page, name, ms = 3000) => { await press(page, page.getByRole('tab', { name, exact: true }).first()); await settle(page, ms); };
async function scroll(page, view, dy, scale) {
  await page.mouse.move(view.width * 0.6, view.height / 2);
  await page.mouse.wheel(0, dy * (scale === 3 ? 9 : 1)); // at x3 a wheel delta moves a ninth (store README)
  await page.waitForTimeout(1500);
}
// Material shows a tooltip where the pointer rests; park it on the app bar's corner, clear of every control.
const unhover = async (page) => { await page.mouse.move(1, 1); await page.waitForTimeout(800); };

async function dump(page, name) {
  if (!process.env.DUMP) return;
  const labels = await page.evaluate(() => [...document.querySelectorAll('flt-semantics')]
    .map((e) => `${e.getAttribute('role') ?? ''}:${(e.getAttribute('aria-label') ?? (e.children.length ? '' : e.textContent) ?? '').replace(/\s+/g, ' ').slice(0, 80)}`)
    .filter((s) => s.length > 2));
  console.log(`--- ${name}\n${[...new Set(labels)].join('\n')}`);
}

// Back out of pushed routes (client detail, dialogs) until the shell is showing again.
async function home(page) {
  for (let i = 0; i < 4; i++) {
    const back = page.getByRole('button', { name: t('back'), exact: true });
    if (!(await back.count())) break;
    await press(page, back.first());
    await settle(page, 1500);
  }
}
// A roster tile is one button named "<client>, <programme>, <days>, <adherence>" (AppCard.semanticLabel).
const tapLabel = async (page, text, ms = 4000) => { await press(page, page.getByRole('button', { name: new RegExp(`^${text},`) }).first()); await settle(page, ms); };
const openClient = (name) => async (page) => { await tap(page, t('consoleNavDashboard'), true); await tapLabel(page, name, 5000); };
// A shell section shows the active client, which opening their detail sets.
const section = (client, name) => async (page) => { await openClient(client)(page); await home(page); await tap(page, name, true, 5000); };

// The Food tab's add buttons sit below a 760 px phone's fold, and a wheel doesn't scroll a touch
// page: open the search on a tall viewport, then return to the phone's size.
async function openFoodSearch(page) {
  for (let i = 0; i < 3; i++) { // back out of an earlier search or food (its back button reads "Zurück Zurück")
    const back = page.getByRole('button', { name: /^Zurück/ });
    if (!(await back.count())) break;
    await press(page, back.first()); await settle(page, 1500);
  }
  await page.setViewportSize({ width: 360, height: 1400 }); await settle(page, 1500);
  // The first meal's add button: with a synced diary, Snacks sits below even this tall viewport (nothing is saved).
  await tab(page, t('food')); await tap(page, /^Lebensmittel zu .* hinzufügen$/, false, 3000);
  await page.setViewportSize({ width: 360, height: 760 }); await settle(page, 1500);
}
// The search field carries no label in the semantics tree; it is the box under the app bar.
async function searchFood(page, text) {
  await typeReliably(page.getByLabel('Nach Lebensmitteln suchen').first(), text); await settle(page, 3000);
}

// The exercise library, from the Training tab (backing out of whatever was open first).
async function openLibrary(page) {
  for (let i = 0; i < 4; i++) {
    const back = page.getByRole('button', { name: /^Zurück/ });
    if (!(await back.count())) break;
    await press(page, back.first()); await settle(page, 1500);
  }
  await tab(page, 'Training'); await tap(page, 'Übungen verwalten', true, 3000);
}

// The library's search box re-renders as it filters, so type once and don't read it back.
async function searchExercise(page, text) {
  const field = page.getByLabel('Übungen suchen...').first();
  await field.click(); await page.waitForTimeout(600);
  await page.keyboard.type(text, { delay: 70 }); await settle(page, 2500);
}

const GROUPS = {
  'console-desktop': {
    view: { width: 1440, height: 900 }, scale: 3, account: TRAINER, themes: ['light'],
    shots: [
      ['dashboard', async () => {}],
      ['client-sophie', openClient('Sophie Keller')],
      ['client-sophie-2', async (page, view, scale) => { await openClient('Sophie Keller')(page); await scroll(page, view, 700, scale); }],
      ['client-sophie-3', async (page, view, scale) => { await openClient('Sophie Keller')(page); await scroll(page, view, 1400, scale); }],
      ['client-sophie-4', async (page, view, scale) => { await openClient('Sophie Keller')(page); await scroll(page, view, 2100, scale); }],
      ['client-tom', openClient('Tom Becker')],
      ['nutrition', section('Sophie Keller', t('consoleNavNutrition'))],
      ['session-review', section('Markus Hahn', t('consoleNavSessionReview'))],
      ['builder', section('Sophie Keller', t('consoleNavBuilder'))],
      ['check-ins', async (page) => { await tap(page, t('consoleNavCheckIns'), false, 4000); }],
      ['programmes', async (page) => { await tap(page, t('consoleNavProgrammes'), true, 4000); }],
      ['messages', section('Sophie Keller', t('consoleNavMessages'))],
      ['invite', async (page) => { await tap(page, t('consoleNavDashboard'), true); await tap(page, t('invite'), true, 3000); }],
      ['roster-table', async (page) => { await tap(page, t('rosterTableView')); }],
    ],
  },
  'console-mobile': {
    view: { width: 390, height: 844 }, scale: 3, account: TRAINER, themes: ['light'],
    shots: [
      ['dashboard', async () => {}],
      // Before the scroll shot: a scrolled roster moves the tile out from under the tap.
      ['client-sophie', async (page) => { await tapLabel(page, 'Sophie Keller', 5000); }],
      ['dashboard-roster', async (page, view, scale) => { await scroll(page, view, 330, scale); }],
      // The coach screens in phone layout, for the info reels' phone frames (src/info/).
      ['client-sophie-2', async (page, view, scale) => { await mtab(page, t('consoleNavDashboardShort')); await tapLabel(page, 'Sophie Keller', 5000); await scroll(page, view, 520, scale); }],
      // Last of the roster shots: it scrolls the roster down to reach Tom.
      ['client-tom', async (page, view, scale) => { await mtab(page, t('consoleNavDashboardShort')); await scroll(page, view, 700, scale); await tapLabel(page, 'Tom Becker', 5000); }],
      ['invite', async (page) => { await mtab(page, t('consoleNavDashboardShort')); await tap(page, t('invite'), true, 3000); }],
      ['session-review', async (page) => { await mtab(page, t('consoleNavSessionReviewShort'), 5000); }],
      ['session-detail', async (page) => { await mtab(page, t('consoleNavSessionReviewShort'), 5000); await tap(page, 'Unterkörper B Sa. 28', false, 4000); }],
      ['nutrition', async (page) => { await mtab(page, t('consoleNavMore')); await tap(page, t('consoleNavNutrition'), false, 5000); }],
      ['nutrition-2', async (page, view, scale) => { await mtab(page, t('consoleNavMore')); await tap(page, t('consoleNavNutrition'), false, 5000); await scroll(page, view, 650, scale); }],
      ['check-ins', async (page) => { await mtab(page, t('consoleNavMore')); await tap(page, t('consoleNavCheckIns'), false, 4000); }],
      ['programmes', async (page) => { await mtab(page, t('consoleNavMore')); await tap(page, t('consoleNavProgrammes'), false, 4000); }],
      // The check-in question reel: the coach's own questions (seeded), and Sophie's answers to them.
      ['checkin-questions', async (page) => { await mtab(page, t('consoleNavMore')); await tap(page, t('consoleNavCheckIns'), false, 4000); await tap(page, 'Fragen', true, 3000); }],
      // The photo strip on Sophie's page (seed-media.mjs), and Nina's demo video: added to Sophie's day as one of
      // Nina's own exercises (a client-made exercise carries no demo), captured unsaved.
      ['client-sophie-photos', async (page, view, scale) => { await mtab(page, t('consoleNavDashboardShort')); await tapLabel(page, 'Sophie Keller', 5000); for (let i = 0; i < 3; i++) await scroll(page, view, 900, scale); }],
      ...[['demo-button', false, 'Rumänisches Kreuzheben', 'Demo-Video für Rumänisches Kreuzheben'], ['demo-editor', true, 'Rumänisches Kreuzheben', 'Demo-Video für Rumänisches Kreuzheben'],
        // Nina's Kniebeuge has no video yet: the editor's empty state is the coach recording their own.
        ['demo-empty', true, 'Kniebeuge', 'Demo-Video für Kniebeuge hinzufügen']].map(([name, open, exercise, label]) => [name, async (page, view, scale) => {
        await mtab(page, t('consoleNavDashboardShort')); await tapLabel(page, 'Sophie Keller', 5000); await home(page);
        await mtab(page, 'Pläne', 5000);
        await press(page, page.getByRole('button', { name: /^Unterkörper A bearbeiten/ }).first()); await settle(page, 4000);
        // The picker's last rows sit below a phone-height dialog, where a tap misses: pick on a tall viewport.
        await page.setViewportSize({ width: view.width, height: 1600 }); await settle(page, 2000);
        await tap(page, 'Übung hinzufügen', true, 3000);
        await press(page, page.getByRole('button', { name: new RegExp(`^${exercise} Deine eigene`) }).first()); await settle(page, 3000);
        await page.setViewportSize(view); await settle(page, 1500);
        await scroll(page, view, 3000, scale); // the new card is the day's last
        const demo = page.getByRole('button', { name: new RegExp(`^${label}`) }).last();
        await demo.waitFor({ state: 'attached', timeout: 20_000 });
        if (open) { await press(page, demo); await settle(page, 6000); }
      }]),
      ['client-sophie-answers', async (page, view, scale) => { await mtab(page, t('consoleNavDashboardShort')); await tapLabel(page, 'Sophie Keller', 5000); await scroll(page, view, 330, scale); }],
    ],
  },
  // Sophie's phone app for the user reels: screens that read only the app's own bundled data (the
  // verified food list, the built-in exercises), so they don't depend on the browser's sync. Light,
  // as her settings are; the older trainee/ shots from the store capture are dark.
  trainee: {
    view: { width: 360, height: 760 }, scale: 3, account: CLIENT, themes: ['light'], mobile: true,
    shots: [
      // The library filtered to one exercise: its name and how it's done, as a user looks it up.
      ...[['bankdruecken', 'Bankdrücken mit Langhantel'], ['rudern', 'Vorgebeugtes Rudern mit Langhantel'], ['schulterdruecken', 'Schulterdrücken mit Langhantel'],
        ['kniebeuge', 'Kniebeuge mit Langhantel'], ['rdl', 'Rumänisches Kreuzheben'], ['wadenheben', 'Wadenheben im Sitzen'],
        ['schraegbank', 'Schrägbankdrücken'], ['latzug', 'Breiter Latzug'], ['split-kniebeuge', 'Split-Kniebeuge mit Kurzhanteln'],
      ].map(([name, q]) => [`ex-${name}`, async (page) => { await openLibrary(page); await searchExercise(page, q); }]),
      ...[['skyr', 'Skyr', /^Skyr, Frischkäse/, '200'], ['magerquark', 'Magerquark', /^Speisequark Magerstufe/, '200'], ['koerniger-frischkaese', 'Körniger', /^Körniger Frischkäse/, '200'],
        ['thunfisch', 'Thunfisch im eigenen', /^Thunfisch im eigenen Saft/, '120'], ['tofu', 'Tofu', /^Tofu 115/, '150'], ['mandeln', 'Mandel', /^Mandel süß \d/, '30'],
        // Weihnachtsmarkt-Check (a portion each, as a stand serves it) and the deli counter (50 g, about three slices).
        ['gluehwein', 'Glühwein', /^Glühwein \d/, '200'], ['rostbratwurst', 'Rostbratwurst', /^Rostbratwurst \d/, '100'],
        ['maronen', 'Marone, gebraten', /^Edelkastanie\/Marone, gebraten/, '100'], ['eierpunsch', 'Eierpunsch', /^Eierpunsch \d/, '200'],
        ['langos', 'Langos', /^Langos/, '150'],
        ['putenbrust', 'Putenbrust', /^Putenbrust, Kochpökelware, geräuchert \d/, '50'], ['kochschinken', 'Kochschinken, Kochpökelware', /^Schwein Kochschinken, Kochpökelware \d/, '50'],
        ['salami', 'Salami', /^Salami \d/, '50'], ['leberwurst', 'Delikatess Leberwurst', /^Delikatess Leberwurst/, '50'],
      ].map(([name, query, result, grams]) => [`food-${name}`, async (page) => {
        await openFoodSearch(page); await searchFood(page, query);
        await press(page, page.getByRole('button', { name: result }).first()); await settle(page, 3000);
        await typeReliably(page.getByLabel('Menge').first(), grams); await page.keyboard.press('Tab'); await settle(page, 1500);
      }]),
    ],
  },
  // Tom, who hasn't checked in this week: the form arrives with his week's numbers already in (check-ins are online-only).
  'client-tom': {
    view: { width: 360, height: 760 }, scale: 3, account: { username: 'tom.becker', password: TRAINER.password }, themes: ['light'], mobile: true,
    shots: [
      ['checkin-form', async (page) => { await press(page, page.getByRole('button', { name: /^Wöchentlicher Check-in fällig/ }).first()); await settle(page, 4000); }],
    ],
  },
  client: {
    view: { width: 360, height: 760 }, scale: 3, account: CLIENT, themes: ['light'], mobile: true,
    shots: [
      // Only screens that show no synced data: the browser client currently never pulls (see ../README.md).
      ['profile', async (page) => { await tab(page, t('profile')); }],
      // Her progress photos (online-only, seed-media.mjs): Übersicht → Gewichtsfortschritt → Fortschrittsfotos.
      ['photos', async (page) => { await tab(page, t('dashboard')); await press(page, page.getByRole('button', { name: /^Gewichtsfortschritt$/ }).first()); await settle(page, 4000);
        await press(page, page.getByRole('button', { name: /^Fortschrittsfotos$/ }).first()); await settle(page, 5000); }],
    ],
  },
};

const [groupArg, shotArg] = process.argv.slice(2);
const groups = groupArg ? groupArg.split(',') : Object.keys(GROUPS);
const only = shotArg ? new Set(shotArg.split(',')) : null;
const browser = await chromium.launch();
for (const g of groups) {
  const { view, scale, account, themes, shots, mobile } = GROUPS[g];
  for (const theme of themes) {
    const ctx = await browser.newContext({ viewport: view, deviceScaleFactor: scale, locale: LANG === 'de' ? 'de-DE' : 'en-US', timezoneId: 'Europe/Berlin',
      colorScheme: theme, ...(mobile ? { userAgent: ANDROID_UA, isMobile: true, hasTouch: true } : {}) });
    const page = await ctx.newPage();
    if (process.env.LOGNET) {
      page.on('response', (r) => { if (r.url().includes(':5080')) console.log('    net', r.status(), r.request().method(), r.url().replace(/^.*:5080/, '')); });
      page.on('console', (m) => { if (!/jsdelivr/.test(m.text())) console.log('    console', m.text().slice(0, 200)); });
    }
    console.log(`${g} (${theme}): signing in as ${account.username}`);
    await signIn(page, view, account, mobile);
    const dir = resolve(OUT, g);
    await mkdir(dir, { recursive: true });
    for (const [name, run] of shots) {
      if (only && !only.has(name)) continue;
      try {
        await home(page);
        await run(page, view, scale);
        await unhover(page);
        await dump(page, name);
        const file = resolve(dir, `${name}.png`);
        await page.screenshot({ path: file });
        console.log(`  ${name}`);
      } catch (e) {
        console.log(`  ${name} FAILED: ${e.message.split('\n').filter((l) => /waiting for|Timeout|Error/.test(l)).slice(0, 2).join(' | ')}`);
      }
      await page.keyboard.press('Escape').catch(() => {});
      await settle(page, 800);
    }
    await ctx.close();
  }
}
await browser.close();
