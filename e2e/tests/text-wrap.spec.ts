import { test, waitForFlutterBoot, enableFlutterSemantics, typeReliably } from '../fixtures/flutter';
import { TRAINEE_CREDENTIALS, TRAINER_CREDENTIALS, UNLINKED_TRAINEE_CREDENTIALS } from '../fixtures/flutter';
import type { Page } from '@playwright/test';
import { existsSync, readFileSync } from 'node:fs';
import { appendFile, mkdir, open, unlink, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { basename, join } from 'node:path';
import { AUDIT_DIR, waitForSync } from '../tools/audit';

/**
 * Every text that wraps or is cut off, in both languages, found by tapping
 * through the app rather than by visiting a list of screens.
 *
 * Flutter web paints text into a canvas, so a line break is invisible to the
 * DOM and to the accessibility tree alike. The bundle under test is built with
 * `--dart-define=FORGE_TEXT_WRAP_PROBE=true`, which installs two functions
 * (lib/core/debug/text_wrap_probe_web.dart):
 *
 * - `forgeTextWrapProbe()` -- every `RichText` laid out taller than one line,
 *   or wider on one line than its box, with the controls it sits inside;
 * - `forgeRenderedTexts()` -- every text laid out at all, which is what lets
 *   `tools/wrap-report.mjs` say which ARB strings a run actually saw on screen
 *   and which it never reached. Without that, "no findings" and "never
 *   looked" read the same.
 *
 * From each root, every safe control is tapped, and every new screen that
 * opens (a dialog, a sheet, a menu, a pushed route) is explored the same way,
 * up to `WRAP_DEPTH` taps deep. A screen is identified by the set of control
 * names on it, so one reached by two routes is explored once. Controls whose
 * name reads as destructive, as leaving the app, or as writing are never
 * tapped; neither are switches, checkboxes and radios, which change settings
 * rather than open anything.
 *
 * Run (see docs/text-wrap-check.md):
 *   WRAP_CHECK=1 npx playwright test text-wrap.spec.ts --project chromium-desktop --workers 3
 *   node tools/wrap-report.mjs
 */
const ENABLED = !!process.env.WRAP_CHECK;
const LOCALES = (process.env.WRAP_LOCALES ?? 'en-US,de-DE').split(',') as Locale[];
const PHONE = Number(process.env.WRAP_PHONE_WIDTH ?? 360);
const DEPTH = Number(process.env.WRAP_DEPTH ?? 3);
const BUDGET = Number(process.env.WRAP_BUDGET ?? 120);
const SHOTS = !!process.env.WRAP_SHOTS;
const OUT = join(AUDIT_DIR, 'wrap');

const ARB_DIR = '../fittnes_tracker/lib/l10n';
const arb = {
  'en-US': JSON.parse(readFileSync(join(ARB_DIR, 'intl_en.arb'), 'utf8')) as Record<string, string>,
  'de-DE': JSON.parse(readFileSync(join(ARB_DIR, 'intl_de.arb'), 'utf8')) as Record<string, string>,
};
type Locale = keyof typeof arb;

/** Never tapped: anything that deletes, signs out, leaves the app, or writes. */
const UNSAFE =
  /delete|lösch|remove|entfern|sign ?out|log ?out|abmeld|discard|verwerf|clear|leeren|reset|zurücksetz|sync|upload|hochlad|download|herunterlad|export|import (fit|csv)|backup|sicherung|restore|wiederherst|share|teilen|camera|kamera|scan|take photo|foto aufnehm|add (progress )?photo|foto hinzufügen|skip|überspring|postpone|verschieb|unlink|leave|verlass|revoke|widerruf|kündig|save|speicher|send|senden|finish|abschließ|beend|submit|absenden|privacy|datenschutz|subscribe|abonnier|purchase|kaufen|restore purchases|seed|debug|^back$|^zurück$|choose a date|datum wählen|delete account|konto löschen|confirm|bestätig|archive|archiv/i;
// Chips are checkboxes and radios in the semantics tree. Switches are left
// alone: they change settings and open nothing.
const TAPPABLE_ROLES = new Set(['button', 'tab', 'menuitem', 'link', 'checkbox', 'radio', 'tappable']);

type Finding = {
  text: string;
  wraps: boolean;
  clipped: boolean;
  lines: number;
  width: number;
  needs: number;
  controls: string[];
  maxLines: number | null;
  overflow: string;
};
type Control = { name: string; role: string; x: number; y: number; onScreen: boolean };
type Step = Control & { siblings: string[] };

async function probe(page: Page): Promise<Finding[]> {
  await page.waitForFunction(() => typeof (window as any).forgeTextWrapProbe === 'function', null, {
    timeout: 10_000,
  });
  return JSON.parse(await page.evaluate(() => (window as any).forgeTextWrapProbe()));
}

async function renderedTexts(page: Page): Promise<string[]> {
  return JSON.parse(await page.evaluate(() => (window as any).forgeRenderedTexts()));
}

/**
 * Every named control in the semantics tree, with where to tap it.
 *
 * Off-screen ones are kept, flagged: a screen's identity has to include them,
 * or scrolling a chip row reads as arriving somewhere new.
 */
async function controls(page: Page): Promise<Control[]> {
  return page.evaluate(() => {
    const out: Control[] = [];
    for (const el of Array.from(document.querySelectorAll('flt-semantics'))) {
      // Flutter only gives an element the button role when the widget says it
      // is one. A plain InkWell card or list row is tappable without a role,
      // and skipping those left most of the app unexplored.
      const role = el.getAttribute('role') ?? (el.hasAttribute('flt-tappable') ? 'tappable' : '');
      if (!role) continue;
      const r = el.getBoundingClientRect();
      if (r.width < 4 || r.height < 4) continue;
      const x = r.left + r.width / 2;
      const y = r.top + r.height / 2;
      const onScreen = x >= 0 && y >= 0 && x <= innerWidth && y <= innerHeight;
      const name = (el.getAttribute('aria-label') || el.textContent || '').trim().replace(/\s+/g, ' ');
      if (name) out.push({ name: name.slice(0, 60), role, x: Math.round(x), y: Math.round(y), onScreen });
    }
    return out;
  });
}

/**
 * Whether a control's name is UI copy (an ARB string) rather than data.
 *
 * A screen is identified by the UI copy on it, not by its data: filtering the
 * exercise list by muscle group changes every row but is still one screen,
 * and exploring each filter as a new one spent a whole budget on chips.
 */
function chromeMatcher(locale: Locale) {
  const exact = new Set<string>();
  const patterns: RegExp[] = [];
  for (const [key, value] of Object.entries(arb[locale])) {
    if (key.startsWith('@') || typeof value !== 'string' || value.length < 2 || value.includes('{') && /\{\w+,\s*(plural|select)/.test(value)) continue;
    if (value.includes('{')) {
      // "{name}" or "{a} · {b}" would match anything at all.
      if (value.replace(/\{[^}]*\}/g, '').replace(/[\s\W]/g, '').length < 3) continue;
      patterns.push(new RegExp('^' + value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/\\\{[^}]*\\\}/g, '.+') + '$', 'i'));
    } else {
      exact.add(value.toLowerCase());
    }
  }
  return (name: string) => {
    const n = name.toLowerCase();
    if (exact.has(n)) return true;
    // Exact only. A prefix match ("Breakfast 0 kcal") looked right until it
    // matched exercise rows: the ARB files carry equipment and muscle names,
    // so "Bauchradtrainer Hold the…" read as UI copy and every filter chip
    // became a new screen.
    return patterns.some((p) => p.test(name));
  };
}

const hash = (s: string) => createHash('sha1').update(s).digest('hex').slice(0, 16);

const signatureWith = (isChrome: (n: string) => boolean) => (cs: Control[]) =>
  [...new Set(cs.filter((c) => isChrome(c.name)).map((c) => `${c.role}:${c.name}`))].sort().join('|');

type Surface = 'signed-out' | 'trainee' | 'unlinked' | 'trainer';
type Root = { surface: Surface; name: string; widths: number[]; open: (h: Helpers) => Promise<void> };
type Helpers = {
  page: Page;
  t: (key: string) => string;
  land: (url?: string) => Promise<void>;
  tapButton: (key: string | RegExp) => Promise<void>;
  tapTab: (key: string) => Promise<void>;
  /** Tap the first button whose name matches any of these keys. */
  tapAny: (...keys: string[]) => Promise<void>;
  /** Type into the n-th text field on screen. */
  typeInto: (text: string, nth?: number) => Promise<void>;
};

const traineeTab = (key: string) => async (h: Helpers) => {
  await h.land();
  await h.tapTab(key);
};
const thenTap = (first: (h: Helpers) => Promise<void>, key: string | RegExp) => async (h: Helpers) => {
  await first(h);
  await h.tapButton(key);
};

const ROOTS: Root[] = [
  { surface: 'signed-out', name: 'login', widths: [PHONE], open: (h) => h.land() },
  { surface: 'signed-out', name: 'register', widths: [PHONE], open: async (h) => { await h.land(); await h.tapButton('register'); } },

  { surface: 'trainee', name: 'dashboard', widths: [PHONE], open: traineeTab('dashboard') },
  { surface: 'trainee', name: 'food', widths: [PHONE], open: traineeTab('food') },
  { surface: 'trainee', name: 'gym', widths: [PHONE], open: traineeTab('navGymShort') },
  { surface: 'trainee', name: 'progress', widths: [PHONE], open: traineeTab('progress') },
  { surface: 'trainee', name: 'profile', widths: [PHONE], open: traineeTab('profile') },
  { surface: 'trainee', name: 'settings', widths: [PHONE], open: (h) => h.land('/settings') },
  { surface: 'trainee', name: 'weight', widths: [PHONE], open: (h) => h.land('/weight-tracking') },
  { surface: 'trainee', name: 'weight-goals', widths: [PHONE], open: (h) => h.land('/weight-goals') },
  { surface: 'trainee', name: 'progress-photos', widths: [PHONE], open: (h) => h.land('/progress-photos') },
  { surface: 'trainee', name: 'meal-templates', widths: [PHONE], open: (h) => h.land('/meal-templates') },
  { surface: 'trainee', name: 'add-food', widths: [PHONE], open: (h) => h.land('/add-food') },
  // Deeper roots, so the depth limit starts where the interesting part is.
  {
    // "Resume" once an earlier tap left a workout in progress.
    surface: 'trainee', name: 'active-workout', widths: [PHONE],
    open: async (h) => { await traineeTab('navGymShort')(h); await h.tapAny('startWorkout', 'resumeWorkout'); },
  },
  { surface: 'trainee', name: 'manage-workouts', widths: [PHONE], open: thenTap(traineeTab('navGymShort'), 'manageWorkouts') },
  {
    // The seeded "Upper / Lower" plan's editor.
    surface: 'trainee', name: 'plan-editor', widths: [PHONE],
    open: async (h) => {
      await thenTap(traineeTab('navGymShort'), 'manageWorkouts')(h);
      await h.tapButton('moreOptions');
      await h.tapAny('editDetails');
    },
  },
  { surface: 'trainee', name: 'new-workout', widths: [PHONE], open: thenTap(thenTap(traineeTab('navGymShort'), 'createOrEditWorkouts'), 'newWorkout') },
  {
    // The wizard's later steps need a name before Next does anything.
    surface: 'trainee', name: 'new-workout-cycle', widths: [PHONE],
    open: async (h) => {
      await thenTap(thenTap(traineeTab('navGymShort'), 'createOrEditWorkouts'), 'newWorkout')(h);
      await h.typeInto('Push Pull Legs');
      await h.tapButton('next');
    },
  },
  {
    // "My foods" / "Search online" only exist once there is a query.
    surface: 'trainee', name: 'food-search-query', widths: [PHONE],
    open: async (h) => { await h.land('/add-food'); await h.typeInto('ban'); },
  },
  { surface: 'trainee', name: 'manage-exercises', widths: [PHONE], open: thenTap(traineeTab('navGymShort'), 'manageExercises') },
  { surface: 'trainee', name: 'food-search', widths: [PHONE], open: thenTap(traineeTab('food'), 'addFoodToCategory') },
  { surface: 'trainee', name: 'account-settings', widths: [PHONE], open: thenTap(traineeTab('profile'), 'accountSettings') },
  { surface: 'trainee', name: 'coach-chat', widths: [PHONE], open: thenTap(traineeTab('profile'), 'coachChat') },
  { surface: 'unlinked', name: 'profile', widths: [PHONE], open: traineeTab('profile') },

  ...(['dashboard', 'messages', 'builder', 'programmes', 'nutrition', 'session-review', 'check-ins'] as const).map(
    (section): Root => ({
      surface: 'trainer', name: `console-${section}`, widths: [PHONE, 1440],
      open: (h) => h.land(`/console/${section}`),
    }),
  ),
  // The builder, Session Review and Nutrition show their empty "pick a client"
  // state until a client is active, which is most of their buttons.
  ...([['builder', 'consoleNavBuilder', 'consoleNavBuilderShort'],
    ['session-review', 'consoleNavSessionReview', 'consoleNavSessionReviewShort'],
    ['nutrition', 'consoleNavNutrition', 'consoleNavNutritionShort']] as const).map(
    ([section, long, short]): Root => ({
      surface: 'trainer', name: `console-${section}-with-client`, widths: [PHONE, 1440],
      open: async (h) => {
        await h.land('/console/dashboard');
        await h.tapButton('rosterTableView').catch(() => {});
        await h.page.getByRole('button', { name: /Robert Meyer/i }).first().click({ timeout: 20_000 });
        await h.page.waitForTimeout(2000);
        // On a phone, Client Detail covers the bottom bar; the client stays
        // selected after leaving it.
        const back = h.page.getByRole('button', { name: /^(Back|Zurück)$/ }).first();
        if (await back.isVisible().catch(() => false)) {
          await back.click();
          await h.page.waitForTimeout(1200);
        }
        // Below the sidebar breakpoint Session Review is behind the bar's More.
        if (section === 'session-review' && (h.page.viewportSize()?.width ?? 0) <= 1024) {
          await h.tapAny('consoleNavMore');
        }
        await h.tapAny(long, short);
      },
    }),
  ),
  {
    surface: 'trainer', name: 'console-client-detail', widths: [PHONE, 1440],
    open: async (h) => {
      await h.land('/console/dashboard');
      await h.tapButton('rosterTableView').catch(() => {});
      await h.page.getByRole('button', { name: /Robert Meyer/i }).first().click({ timeout: 20_000 });
      await h.page.waitForTimeout(2000);
    },
  },
];

const CREDENTIALS = {
  trainee: TRAINEE_CREDENTIALS,
  unlinked: UNLINKED_TRAINEE_CREDENTIALS,
  trainer: TRAINER_CREDENTIALS,
};

for (const locale of LOCALES) {
  test.describe(`text wrap ${locale}`, () => {
    test.skip(!ENABLED, 'set WRAP_CHECK=1 against a probe build and a seeded API');
    test.describe.configure({ mode: 'parallel' });
    test.use({ locale });

    for (const root of ROOTS) {
      for (const width of root.widths) {
        test(`${locale} @ ${width} ${root.surface} ${root.name}`, async ({ page }) => {
          test.setTimeout(3_600_000);
          await page.setViewportSize({ width, height: width < 600 ? 800 : 900 });
          page.context().on('page', (p) => p.close());
          await explore(page, locale, width, root);
        });
      }
    }
  });
}

async function explore(page: Page, locale: Locale, width: number, root: Root) {
  const t = (key: string) => {
    const v = arb[locale][key];
    if (!v) throw new Error(`missing ARB key ${key} for ${locale}`);
    return v;
  };
  const pattern = (key: string) =>
    new RegExp('^' + t(key).replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/\\\{[^}]*\\\}/g, '.*'), 'i');

  const isChrome = chromeMatcher(locale);
  const signature = signatureWith(isChrome);
  const navNames = new Set(['dashboard', 'food', 'navGymShort', 'gym', 'progress', 'profile',
    'consoleNavDashboard', 'consoleNavMessages', 'consoleNavBuilder', 'consoleNavNutrition',
    'consoleNavProgrammes', 'consoleNavSessionReview', 'consoleNavCheckIns', 'consoleNavDashboardShort',
    'consoleNavMessagesShort', 'consoleNavBuilderShort', 'consoleNavProgrammesShort',
    'consoleNavNutritionShort', 'consoleNavSessionReviewShort', 'consoleNavCheckInsShort',
    'consoleNavMore'].map(t));
  // By position as well as name: the Progress screen's own "Gym" tab and
  // Client Detail's "Nutrition" tab share a name with a nav destination.
  const isNav = (c: Control) =>
    navNames.has(c.name) && (c.y > (width < 600 ? 800 : 900) - 100 || (width > 1024 && c.x < 260));
  const found: Array<Finding & { screen: string }> = [];
  const rendered = new Set<string>();
  const visited: string[] = [];
  const unreached: string[] = [];
  let taps = 0;
  const log: string[] = [];
  let lastRestore = '';

  const h: Helpers = {
    page,
    t,
    land: async (url = '/') => {
      await page.goto(url);
      await waitForFlutterBoot(page);
      await enableFlutterSemantics(page);
      await page.waitForTimeout(2500);
      // A workout started by an earlier tap greets every later load.
      const discard = page.getByRole('button', { name: t('discardWorkout'), exact: true });
      if (await discard.first().isVisible().catch(() => false)) {
        await discard.first().click();
        await page.waitForTimeout(800);
      }
    },
    tapButton: async (key) => {
      const name = typeof key === 'string' ? pattern(key) : key;
      await page.getByRole('button', { name }).first().click({ timeout: 15_000 });
      await page.waitForTimeout(1800);
    },
    tapAny: async (...keys) => {
      const name = new RegExp(keys.map((k) => pattern(k).source).join('|'), 'i');
      await page.getByRole('button', { name }).or(page.getByRole('tab', { name })).first().click({ timeout: 15_000 });
      await page.waitForTimeout(1800);
    },
    typeInto: async (text, nth = 0) => {
      const field = page.getByRole('textbox').nth(nth);
      await field.click({ timeout: 15_000 });
      await field.pressSequentially(text, { delay: 40 });
      await page.waitForTimeout(1500);
    },
    tapTab: async (key) => {
      const name = t(key);
      await page.getByRole('tab', { name, exact: true }).or(page.getByRole('button', { name, exact: true }))
        .first().click({ timeout: 15_000 });
      await page.waitForTimeout(1500);
    },
  };

  async function record(screen: string) {
    for (let i = 0; i < 3; i++) {
      // WRAP_SHOTS=1 keeps a picture of every screen at each scroll position,
      // for a design review by eye: the probe only knows about wrapping.
      if (SHOTS) {
        const file = join(OUT, 'shots', `${locale}-${width}-${root.surface}-${hash(screen)}-${i}.png`);
        if (!existsSync(file)) {
          await mkdir(join(OUT, 'shots'), { recursive: true });
          await page.screenshot({ path: file });
          await appendFile(join(OUT, 'shots', 'index.tsv'), `${basename(file)}\t${screen}\n`);
        }
      }
      for (const f of await probe(page)) {
        if (!found.some((x) => x.text === f.text && x.width === f.width)) found.push({ ...f, screen });
      }
      for (const s of await renderedTexts(page)) rendered.add(s);
      if (i < 2) {
        await page.mouse.move(width / 2, width < 600 ? 400 : 450);
        await page.mouse.wheel(0, 700);
        await page.waitForTimeout(350);
      }
    }
    await page.mouse.wheel(0, -5000);
    await page.waitForTimeout(350);
  }

  async function replay(path: Step[]) {
    await root.open(h);
    for (const step of path) {
      await page.mouse.click(step.x, step.y);
      await page.waitForTimeout(1300);
    }
  }

  /** Back to the state `sig` describes: Esc, then Back, then a full replay. */
  async function restore(sig: string, path: Step[]) {
    if (signature(await controls(page)) === sig) { lastRestore = 'none'; return; }
    await page.keyboard.press('Escape');
    await page.waitForTimeout(500);
    if (signature(await controls(page)) === sig) { lastRestore = 'esc'; return; }
    const back = page.getByRole('button', { name: /^(Back|Zurück|Close|Schließen|Cancel|Abbrechen)$/ }).first();
    if (await back.isVisible().catch(() => false)) {
      await back.click().catch(() => {});
      await page.waitForTimeout(1000);
      if (signature(await controls(page)) === sig) { lastRestore = 'back'; return; }
    }
    lastRestore = 'replay';
    await replay(path);
  }

  // Sign in once; later loads keep the session.
  await h.land();
  if (root.surface !== 'signed-out') {
    await signIn(page, t, CREDENTIALS[root.surface], () => record('profile setup'));
    if (root.surface === 'trainee') await waitForSync(page, 180_000);
    else await page.waitForTimeout(4000);
  }

  // Screens explored by any test at this locale and width, so two roots that
  // reach the same dialog do not both spend their budget on it.
  const seenFile = join(OUT, `seen-${locale}-${width}.txt`);
  await mkdir(OUT, { recursive: true });
  const seenElsewhere = (sig: string) => {
    try {
      return readFileSync(seenFile, 'utf8').split('\n').includes(hash(sig));
    } catch {
      return false;
    }
  };
  const seen = new Set<string>();
  const markSeen = async (sig: string) => {
    seen.add(sig);
    await appendFile(seenFile, hash(sig) + '\n');
  };

  /** True when most of `before`'s UI copy is still there: a filter, a toggle, an expanded card. */
  const inPlace = (before: string, after: string) => {
    const a = before.split('|').filter(Boolean);
    if (!a.length) return false;
    const b = new Set(after.split('|'));
    return a.filter((x) => b.has(x)).length / a.length >= 0.7;
  };

  const queue: Array<{ path: Step[]; label: string }> = [{ path: [], label: root.name }];
  try {
    await replay([]);
  } catch (err) {
    unreached.push(`${root.name}: ${String(err).split('\n')[0].slice(0, 160)}`);
    queue.length = 0;
  }

  while (queue.length && taps < BUDGET) {
    const { path, label } = queue.shift()!;
    try {
      if (path.length) await replay(path);
      const here = await controls(page);
      const sig = signature(here);
      if (seen.has(sig) || (path.length && seenElsewhere(sig))) continue;
      await markSeen(sig);
      visited.push(label);
      await record(label);
      if (path.length >= DEPTH) continue;

      // A control also present on the screen this one was opened from was
      // already tapped there. Nav destinations are other roots. Data rows (a
      // food, an exercise, a client) all open the same screen, so two of them
      // are enough.
      const parentNames = new Set(path.length ? path[path.length - 1].siblings : []);
      let dataRows = 0;
      const names: string[] = [];
      for (const c of here) {
        if (!c.onScreen || names.includes(c.name)) continue;
        if (!TAPPABLE_ROLES.has(c.role) || UNSAFE.test(c.name) || parentNames.has(c.name) || isNav(c)) continue;
        if (!isChrome(c.name) && dataRows++ >= 2) continue;
        names.push(c.name);
      }
      const siblings = here.map((c) => c.name);

      for (const name of names) {
        if (taps >= BUDGET) break;
        try {
          // Found by name each time: an in-place change can move things.
          let current = await controls(page);
          if (!inPlace(sig, signature(current))) {
            await restore(sig, path);
            current = await controls(page);
          }
          const c = current.find((x) => x.name === name && x.onScreen);
          if (!c) {
            log.push(`${label} > ${name} :: not found`);
            continue;
          }
          taps++;
          await page.mouse.click(c.x, c.y);
          await page.waitForTimeout(1200);
          const afterSig = signature(await controls(page));
          const fresh = afterSig !== sig && !seen.has(afterSig) && !seenElsewhere(afterSig);
          if (fresh) {
            await record(`${label} > ${name}`);
            queue.push({ path: [...path, { ...c, siblings }], label: `${label} > ${name}` });
          }
          const stay = inPlace(sig, afterSig);
          if (!stay) await restore(sig, path);
          log.push(`${label} > ${name} :: ${afterSig === sig ? 'same' : fresh ? 'NEW' : 'seen'}${stay ? ' (in place)' : ` / ${lastRestore}`}`);
        } catch (err) {
          unreached.push(`${label} > ${name}: ${String(err).split('\n')[0].slice(0, 160)}`);
          await replay(path).catch(() => {});
        }
      }
    } catch (err) {
      unreached.push(`${label}: ${String(err).split('\n')[0].slice(0, 160)}`);
    }
  }

  await mkdir(OUT, { recursive: true });
  await writeFile(
    join(OUT, `${locale}-${width}-${root.surface}-${root.name}.json`),
    JSON.stringify({ locale, width, root: root.name, surface: root.surface, taps, visited, unreached, log, found, rendered: [...rendered] }, null, 2),
  );
}

/**
 * At most four sign-ins a minute across every worker.
 *
 * The API allows five auth requests a minute per IP (the "auth" rate limit
 * policy), and a token refresh counts. Six workers signing in at once from
 * one machine went over it: a login was refused outright, or a refresh was,
 * and the app correctly treated that session as over -- which reads, from
 * here, as a test that signed in and then found itself on the login screen.
 */
async function paceSignIn() {
  const file = join(OUT, 'sign-ins.txt');
  const lock = file + '.lock';
  await mkdir(OUT, { recursive: true });
  for (;;) {
    let handle;
    try {
      handle = await open(lock, 'wx');
    } catch {
      await new Promise((r) => setTimeout(r, 500));
      continue;
    }
    try {
      let recent: number[] = [];
      try {
        recent = readFileSync(file, 'utf8').split('\n').filter(Boolean).map(Number)
          .filter((t) => Date.now() - t < 65_000);
      } catch {}
      if (recent.length < 4) {
        await writeFile(file, [...recent, Date.now()].join('\n') + '\n');
        return;
      }
    } finally {
      await handle.close();
      await unlink(lock);
    }
    await new Promise((r) => setTimeout(r, 3000));
  }
}

async function signIn(
  page: Page,
  t: (key: string) => string,
  creds: { username: string; password: string },
  onSetup: () => Promise<void>,
) {
  const login = page.getByRole('button', { name: t('login'), exact: true });
  await login.waitFor({ state: 'attached', timeout: 60_000 });
  await typeReliably(page.getByRole('textbox', { name: t('username') }), creds.username);
  await typeReliably(page.getByLabel(t('password')), creds.password);
  // A refused login (429) hides the button while it is in flight and then
  // shows it again, so "the button went away" is not "signed in". Wait for
  // somewhere past the login screen, and try again if it comes back.
  const arrived = page.getByRole('tablist').first()
    .or(page.getByRole('button', { name: t('profileSetupSkip') }))
    .or(page.getByRole('button', { name: t('consoleNavDashboard'), exact: true }));
  for (let attempt = 1; ; attempt++) {
    await paceSignIn();
    await login.click();
    try {
      await arrived.first().waitFor({ state: 'attached', timeout: 30_000 });
      break;
    } catch (err) {
      if (attempt === 4) throw err;
    }
  }
  const later = page.getByRole('button', { name: t('profileSetupSkip') });
  await Promise.race([
    later.waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
    page.getByRole('tablist').first().waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
    page.getByRole('button', { name: t('consoleNavDashboard'), exact: true }).first()
      .waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
  ]);
  if (await later.count()) {
    await onSetup();
    await later.click();
  }
}
