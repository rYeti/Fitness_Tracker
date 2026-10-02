import { test, expect, waitForFlutterBoot, enableFlutterSemantics, typeReliably } from '../fixtures/flutter';
import { TRAINEE_CREDENTIALS, TRAINER_CREDENTIALS } from '../fixtures/flutter';
import type { Page } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { mkdir, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { AUDIT_DIR } from '../tools/audit';

/**
 * Every text that wraps or is cut off, in both languages, at phone and console
 * widths.
 *
 * Flutter web paints text into a canvas, so a line break is invisible to the
 * DOM and to the accessibility tree alike. The bundle under test is built with
 * `--dart-define=FORGE_TEXT_WRAP_PROBE=true`, which installs
 * `window.forgeTextWrapProbe()` (lib/core/debug/text_wrap_probe_web.dart): it
 * walks the element tree and reports every `RichText` whose laid-out height is
 * more than one line, or whose one-line width does not fit its box, together
 * with the kinds of control it sits inside.
 *
 * Run: WRAP_CHECK=1 npx playwright test text-wrap.spec.ts --project chromium-desktop
 */
const ENABLED = !!process.env.WRAP_CHECK;

const ARB_DIR = '../fittnes_tracker/lib/l10n';
const arb = {
  'en-US': JSON.parse(readFileSync(join(ARB_DIR, 'intl_en.arb'), 'utf8')) as Record<string, string>,
  'de-DE': JSON.parse(readFileSync(join(ARB_DIR, 'intl_de.arb'), 'utf8')) as Record<string, string>,
};
type Locale = keyof typeof arb;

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

const SCREENS: Array<[Locale, number]> = [];
for (const locale of ['en-US', 'de-DE'] as Locale[]) {
  for (const width of [360, 412, 800, 1440]) SCREENS.push([locale, width]);
}

for (const [locale, width] of SCREENS) {
  const t = (key: string) => {
    const v = arb[locale][key];
    if (!v) throw new Error(`missing ARB key ${key} for ${locale}`);
    return v;
  };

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
      const discard = page.getByRole('button', { name: t('discardWorkout'), exact: true });
      if (await discard.first().isVisible().catch(() => false)) await discard.first().click();
    }

    async function record(page: Page, screen: string) {
      // Scroll the main scrollable a few times so lazily built rows are laid out too.
      for (let i = 0; i < 4; i++) {
        for (const f of await probe(page)) {
          if (!found.some((x) => x.screen === screen && x.text === f.text)) found.push({ ...f, screen });
        }
        await page.mouse.move(width / 2, 400);
        await page.mouse.wheel(0, 600);
        await page.waitForTimeout(500);
      }
    }

    async function visit(page: Page, screen: string, open: () => Promise<void>) {
      try {
        await open();
        await page.waitForTimeout(1500);
        await record(page, screen);
      } catch (err) {
        unreached.push(`${screen}: ${String(err).split('\n')[0].slice(0, 140)}`);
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
      await page.waitForTimeout(4000);
    }

    const tab = (page: Page, name: string) =>
      page.getByRole('tab', { name, exact: true }).or(page.getByRole('button', { name, exact: true })).first();

    const button = (page: Page, key: string) =>
      page.getByRole('button', { name: new RegExp(t(key).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i') }).first();

    test('signed out', async ({ page }) => {
      test.setTimeout(300_000);
      await land(page);
      await record(page, 'Login');
      await visit(page, 'ForgotPassword', async () => {
        await button(page, 'forgotPassword').click();
      });
      await land(page);
      await visit(page, 'Register', async () => {
        await page.getByRole('button', { name: t('register'), exact: true }).first().click();
      });
    });

    test('trainee', async ({ page }) => {
      test.setTimeout(900_000);
      await land(page);
      await signIn(page, TRAINEE_CREDENTIALS);
      await page.waitForTimeout(6000);

      for (const key of ['dashboard', 'food', 'gym', 'progress', 'profile']) {
        await visit(page, `tab:${key}`, async () => {
          await tab(page, t(key)).click({ timeout: 15_000 });
          await page.waitForTimeout(1500);
        });
      }

      for (const url of ['/weight-tracking', '/weight-goals', '/meal-templates', '/add-food', '/settings']) {
        await visit(page, url, () => land(page, url));
      }

      const gym = async () => {
        await land(page);
        await tab(page, t('gym')).click({ timeout: 15_000 });
        await page.waitForTimeout(2000);
      };
      await visit(page, 'gym:manageWorkouts', async () => {
        await gym();
        await button(page, 'manageWorkouts').click({ timeout: 15_000 });
      });
      await visit(page, 'gym:manageWorkouts:importOptions', async () => {
        await button(page, 'importOptions').click({ timeout: 15_000 });
      });
      await visit(page, 'gym:manageWorkouts:moreOptions', async () => {
        await gym();
        await button(page, 'manageWorkouts').click({ timeout: 15_000 });
        await page.waitForTimeout(1500);
        await button(page, 'moreOptions').click({ timeout: 15_000 });
      });
      await visit(page, 'gym:editDetails', async () => {
        await button(page, 'editDetails').click({ timeout: 15_000 });
      });
      await visit(page, 'gym:createOrEdit', async () => {
        await gym();
        await button(page, 'createOrEditWorkouts').click({ timeout: 15_000 });
      });
      await visit(page, 'gym:newWorkout', async () => {
        await button(page, 'newWorkout').click({ timeout: 15_000 });
      });
      await visit(page, 'gym:appBarActions', async () => {
        await gym();
        // Every app bar action on the Gym tab, one at a time.
        const actions = await page.getByRole('button').evaluateAll((els) =>
          els.filter((e) => e.getBoundingClientRect().top < 70 && e.getBoundingClientRect().left > 100)
            .map((e) => e.getAttribute('aria-label') ?? e.textContent ?? ''));
        for (const name of actions.filter(Boolean)) {
          await gym();
          await page.getByRole('button', { name, exact: true }).first().click({ timeout: 10_000 }).catch(() => {});
          await page.waitForTimeout(1500);
          await record(page, `gym:appbar:${name}`);
        }
      });
      await visit(page, 'gym:startWorkout', async () => {
        await land(page);
        await tab(page, t('gym')).click({ timeout: 15_000 });
        await page.waitForTimeout(2000);
        // Walk forward until a day has a workout to start.
        for (let i = 0; i < 7; i++) {
          if (await button(page, 'startWorkout').count()) break;
          await page.getByRole('button', { name: /next|nächst/i }).first().click().catch(() => {});
          await page.waitForTimeout(800);
        }
        await record(page, 'gym:dayWithWorkout');
        await button(page, 'startWorkout').click({ timeout: 15_000 });
        await page.waitForTimeout(3000);
      });

      await visit(page, 'food:addFood', async () => {
        await land(page);
        await tab(page, t('food')).click({ timeout: 15_000 });
        await page.waitForTimeout(1500);
        await page.getByRole('button', { name: new RegExp(t('food').slice(0, 3), 'i') }).first();
        await page.getByRole('button', { name: /Add food to|hinzufügen/i }).first().click({ timeout: 15_000 });
      });
      await visit(page, 'food:foodDetail', async () => {
        await land(page);
        await tab(page, t('food')).click({ timeout: 15_000 });
        await page.waitForTimeout(1500);
        await page.getByRole('button', { name: /Rolled Oats|Chicken Breast|Banana/i }).first().click({ timeout: 15_000 });
      });

      await visit(page, 'profile:accountSettings', async () => {
        await land(page);
        await tab(page, t('profile')).click({ timeout: 15_000 });
        await page.waitForTimeout(1500);
        await button(page, 'accountSettings').click({ timeout: 15_000 });
      });
      await visit(page, 'profile:coachChat', async () => {
        await land(page);
        await tab(page, t('profile')).click({ timeout: 15_000 });
        await page.waitForTimeout(1500);
        await button(page, 'coachChat').click({ timeout: 15_000 });
        await page.waitForTimeout(2500);
      });
      await visit(page, 'progress:menus', async () => {
        await land(page);
        await tab(page, t('progress')).click({ timeout: 15_000 });
      });

      expect(found.length + unreached.length).toBeGreaterThanOrEqual(0);
    });

    test('trainer console', async ({ page }) => {
      test.setTimeout(900_000);
      await land(page);
      await signIn(page, TRAINER_CREDENTIALS);
      for (const section of ['dashboard', 'messages', 'builder', 'nutrition', 'session-review']) {
        await visit(page, `console:${section}`, () => land(page, `/console/${section}`));
      }
      await visit(page, 'console:invite', async () => {
        await land(page, '/console/dashboard');
        await button(page, 'invite').click({ timeout: 15_000 });
      });
      await visit(page, 'console:clientDetail', async () => {
        await land(page, '/console/dashboard');
        await button(page, 'rosterTableView').click({ timeout: 10_000 }).catch(() => {});
        await page.waitForTimeout(1500);
        await page.getByRole('button', { name: /Robert Meyer/i }).first().click({ timeout: 20_000 });
        await page.waitForTimeout(2500);
      });
      await visit(page, 'console:clientDetail:tabs', async () => {
        const tabs = await page.getByRole('tab').evaluateAll((els) => els.map((e) => e.textContent ?? ''));
        for (const name of tabs.filter(Boolean)) {
          await page.getByRole('tab', { name, exact: true }).first().click().catch(() => {});
          await page.waitForTimeout(1500);
          await record(page, `console:clientDetail:tab:${name}`);
        }
      });
    });
  });
}
