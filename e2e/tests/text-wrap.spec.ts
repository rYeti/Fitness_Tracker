import { test, waitForFlutterBoot, enableFlutterSemantics, typeReliably } from '../fixtures/flutter';
import { TRAINEE_CREDENTIALS, TRAINER_CREDENTIALS } from '../fixtures/flutter';
import type { Page } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { mkdir, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { AUDIT_DIR, waitForSync } from '../tools/audit';

/**
 * Every text that wraps or is cut off, in both languages, at phone and console
 * widths.
 *
 * Flutter web paints text into a canvas, so a line break is invisible to the
 * DOM and to the accessibility tree alike. The bundle under test is built with
 * `--dart-define=FORGE_TEXT_WRAP_PROBE=true`, which installs
 * `window.forgeTextWrapProbe()` (lib/core/debug/text_wrap_probe_web.dart): it
 * walks the element tree and reports every `RichText` whose laid-out height is
 * more than one line, or whose one-line width does not fit its box, with the
 * kinds of control it sits inside.
 *
 * Each root screen is opened, probed, and then every safe control on it is
 * tapped once -- by position, from a fresh load each time -- and whatever it
 * opens (a dialog, a sheet, a menu, a pushed screen) is probed too. Controls
 * whose name reads as destructive or as leaving the app are never tapped.
 *
 * Run (see docs/text-wrap-check.md):
 *   WRAP_CHECK=1 npx playwright test text-wrap.spec.ts --project chromium-desktop
 * Results: audit-out/wrap-<locale>-<width>.json, and `node tools/wrap-report.mjs`.
 */
const ENABLED = !!process.env.WRAP_CHECK;
const WIDTHS = (process.env.WRAP_WIDTHS ?? '360,412,800,1440').split(',').map(Number);
const LOCALES = (process.env.WRAP_LOCALES ?? 'en-US,de-DE').split(',') as Locale[];

const ARB_DIR = '../fittnes_tracker/lib/l10n';
const arb = {
  'en-US': JSON.parse(readFileSync(join(ARB_DIR, 'intl_en.arb'), 'utf8')) as Record<string, string>,
  'de-DE': JSON.parse(readFileSync(join(ARB_DIR, 'intl_de.arb'), 'utf8')) as Record<string, string>,
};
type Locale = keyof typeof arb;

/** Never tapped: anything that deletes, signs out, leaves the app, or writes. */
const UNSAFE =
  /delete|lösch|remove|entfern|sign ?out|log ?out|abmeld|discard|verwerf|clear|leer|reset|zurücksetz|sync|upload|hochlad|download|herunterlad|export|import|backup|sicherung|restore|wiederherst|share|teil|camera|kamera|scan|photo|foto|video|attach|anhang|unlink|leave|verlass|revoke|widerruf|cancel subscription|kündig|save|speicher|send|senden|finish|abschließ|beend|complete|submit|privacy|datenschutz|manage subscription|abo|seed|debug|back|zurück|close|schließ|choose a date|datum wählen/i;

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

async function probe(page: Page): Promise<Finding[]> {
  await page.waitForFunction(() => typeof (window as any).forgeTextWrapProbe === 'function', null, {
    timeout: 10_000,
  });
  return JSON.parse(await page.evaluate(() => (window as any).forgeTextWrapProbe()));
}

type Control = { name: string; x: number; y: number };

/** Every visible, named control on screen, with where to tap it. */
async function controls(page: Page): Promise<Control[]> {
  return page.evaluate(() => {
    const roles = new Set(['button', 'tab', 'menuitem', 'link', 'checkbox', 'radio', 'switch']);
    const out: Control[] = [];
    for (const el of Array.from(document.querySelectorAll('flt-semantics'))) {
      if (!roles.has(el.getAttribute('role') ?? '')) continue;
      const r = el.getBoundingClientRect();
      if (r.width < 4 || r.height < 4) continue;
      const x = r.left + r.width / 2;
      const y = r.top + r.height / 2;
      if (x < 0 || y < 0 || x > innerWidth || y > innerHeight) continue;
      const name = (el.getAttribute('aria-label') || el.textContent || '').trim().replace(/\s+/g, ' ');
      if (name) out.push({ name: name.slice(0, 60), x: Math.round(x), y: Math.round(y) });
    }
    return out;
  });
}

for (const locale of LOCALES) {
  for (const width of WIDTHS) {
    const t = (key: string) => {
      const v = arb[locale][key];
      if (!v) throw new Error(`missing ARB key ${key} for ${locale}`);
      return v;
    };
    const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

    test.describe(`text wrap — ${locale} @ ${width}`, () => {
      test.skip(!ENABLED, 'set WRAP_CHECK=1 against a probe build and a seeded API');
      // One worker per describe, so `found` holds every test's results when afterAll writes it.
      test.describe.configure({ mode: 'default' });
      test.use({ locale, viewport: { width, height: width < 600 ? 800 : 900 } });

      const found: Array<Finding & { screen: string }> = [];
      const unreached: string[] = [];

      test.afterAll(async () => {
        await mkdir(AUDIT_DIR, { recursive: true });
        await writeFile(
          join(AUDIT_DIR, `wrap-${locale}-${width}.json`),
          JSON.stringify({ found, unreached }, null, 2),
        );
      });

      async function land(page: Page, url = '/') {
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
      }

      async function record(page: Page, screen: string) {
        // Scroll a few times so lazily built rows are laid out and probed too.
        for (let i = 0; i < 3; i++) {
          for (const f of await probe(page)) {
            if (!found.some((x) => x.screen === screen && x.text === f.text)) found.push({ ...f, screen });
          }
          await page.mouse.move(width / 2, width < 600 ? 400 : 450);
          await page.mouse.wheel(0, 700);
          await page.waitForTimeout(400);
        }
      }

      const tab = (page: Page, name: string) =>
        page.getByRole('tab', { name, exact: true }).or(page.getByRole('button', { name, exact: true })).first();
      const button = (page: Page, key: string) =>
        page.getByRole('button', { name: new RegExp(escape(t(key)), 'i') }).first();

      /**
       * Open a root screen, probe it, then tap each safe control on it once
       * and probe what that opens. `open` must bring the root back from a
       * fresh load, because a tap can navigate anywhere.
       */
      async function explore(page: Page, root: string, open: () => Promise<void>, skip: string[] = []) {
        try {
          await open();
          await page.waitForTimeout(1200);
        } catch (err) {
          unreached.push(`${root}: ${String(err).split('\n')[0].slice(0, 140)}`);
          return;
        }
        await record(page, root);
        await open();
        await page.waitForTimeout(1200);
        const targets = (await controls(page)).filter(
          (c) => !UNSAFE.test(c.name) && !skip.includes(c.name),
        );
        for (const c of targets) {
          try {
            await open();
            await page.waitForTimeout(1000);
            await page.mouse.click(c.x, c.y);
            await page.waitForTimeout(1500);
            await record(page, `${root} > ${c.name}`);
          } catch (err) {
            unreached.push(`${root} > ${c.name}: ${String(err).split('\n')[0].slice(0, 140)}`);
          }
        }
      }

      async function signIn(page: Page, creds: { username: string; password: string }) {
        const login = page.getByRole('button', { name: t('login'), exact: true });
        await login.waitFor({ state: 'attached', timeout: 60_000 });
        await typeReliably(page.getByRole('textbox', { name: t('username') }), creds.username);
        await typeReliably(page.getByLabel(t('password')), creds.password);
        await login.click();
        await login.waitFor({ state: 'detached', timeout: 60_000 });
        const later = page.getByRole('button', { name: t('profileSetupSkip') });
        await Promise.race([
          later.waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
          page.getByRole('tablist').first().waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
          page.getByRole('button', { name: t('consoleNavDashboard'), exact: true }).first()
            .waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
        ]);
        if (await later.count()) {
          await record(page, 'ProfileSetup');
          await later.click();
        }
      }

      test('signed out', async ({ page }) => {
        test.setTimeout(600_000);
        page.context().on('page', (p) => p.close());
        await explore(page, 'Login', () => land(page));
        await explore(page, 'Register', async () => {
          await land(page);
          await page.getByRole('button', { name: t('register'), exact: true }).first().click();
        });
      });

      test('trainee', async ({ page }) => {
        test.setTimeout(3_600_000);
        page.context().on('page', (p) => p.close());
        await land(page);
        await signIn(page, TRAINEE_CREDENTIALS);
        // Every trainee screen reads the local database the first pull fills.
        await waitForSync(page, 90_000);

        const navKeys = ['dashboard', 'food', 'gym', 'progress', 'profile'];
        const navNames = navKeys.map(t);
        const onTab = (key: string) => async () => {
          await land(page);
          await tab(page, t(key)).click({ timeout: 15_000 });
          await page.waitForTimeout(1500);
        };
        for (const key of navKeys) await explore(page, `tab:${key}`, onTab(key), navNames);

        for (const url of ['/weight-tracking', '/weight-goals', '/meal-templates', '/add-food', '/settings']) {
          await explore(page, url, () => land(page, url), navNames);
        }

        const then = (first: () => Promise<void>, key: string | RegExp) => async () => {
          await first();
          const target = typeof key === 'string' ? button(page, key) : page.getByRole('button', { name: key }).first();
          await target.click({ timeout: 15_000 });
          await page.waitForTimeout(2000);
        };
        await explore(page, 'gym > workout', then(onTab('gym'), 'startWorkout'), navNames);
        await explore(page, 'gym > manage workouts', then(onTab('gym'), 'manageWorkouts'), navNames);
        await explore(page, 'gym > manage exercises', then(onTab('gym'), 'manageExercises'), navNames);
        await explore(page, 'gym > create or edit', then(onTab('gym'), 'createOrEditWorkouts'), navNames);
        await explore(page, 'gym > new workout', then(then(onTab('gym'), 'createOrEditWorkouts'), 'newWorkout'), navNames);
        await explore(page, 'food > add food', then(onTab('food'), new RegExp('^' + escape(t('addFoodToCategory')).replace('\\{category\\}', '.*'), 'i')), navNames);
        await explore(page, 'food > food detail', then(onTab('food'), /Rolled Oats|Chicken Breast|Banana|Haferflocken|Hähnchen|Banane/i), navNames);
        await explore(page, 'profile > account settings', then(onTab('profile'), 'accountSettings'), navNames);
        await explore(page, 'profile > coach chat', then(onTab('profile'), 'coachChat'), navNames);
      });

      test('trainer console', async ({ page }) => {
        test.setTimeout(3_600_000);
        page.context().on('page', (p) => p.close());
        await land(page);
        await signIn(page, TRAINER_CREDENTIALS);
        await page.waitForTimeout(4000);
        for (const section of ['dashboard', 'messages', 'builder', 'nutrition', 'session-review']) {
          await explore(page, `console:${section}`, () => land(page, `/console/${section}`));
        }
        await explore(page, 'console:client detail', async () => {
          await land(page, '/console/dashboard');
          await button(page, 'rosterTableView').click({ timeout: 10_000 }).catch(() => {});
          await page.waitForTimeout(1200);
          await page.getByRole('button', { name: /Robert Meyer/i }).first().click({ timeout: 20_000 });
          await page.waitForTimeout(2500);
        });
      });
    });
  }
}
