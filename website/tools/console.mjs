// Shared helpers for driving the real Trainer Console and trainee app in a
// browser. Flutter web paints into a canvas, so everything is found through its
// semantics tree, as e2e/fixtures/flutter.ts explains; these are the same
// steps, without the test runner.
import { chromium } from '/opt/node-tools/node_modules/playwright/index.mjs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const APP = process.env.APP_URL ?? 'http://localhost:4173/';

/** Every demo account's password (demo-seed.mjs). Local data only. */
export const PASSWORD = 'DemoWeek!2026';

const here = dirname(fileURLToPath(import.meta.url));

/**
 * A browser profile kept per account, so the same "device" is used every time.
 * Chat is end-to-end encrypted to the devices that existed when a message was
 * sent: a fresh browser is a new device and shows "can't be decrypted" for
 * every earlier message, exactly as a new phone would.
 */
export function profile(username, { viewport, locale }) {
  return chromium.launchPersistentContext(join(here, '.profiles', username), {
    viewport, deviceScaleFactor: 2, locale, timezoneId: 'Europe/Berlin',
    isMobile: viewport.width < 600, hasTouch: viewport.width < 600,
  });
}

export async function boot(page) {
  await page.goto(APP);
  await page.locator('flt-semantics-placeholder').waitFor({ state: 'attached', timeout: 90_000 });
  await page.locator('flt-semantics-placeholder[role="button"]').evaluate((el) => el.click());
  await page.locator('flt-semantics[role], flt-semantics[aria-label]').first().waitFor({ state: 'attached', timeout: 30_000 });
}

/** Flutter drops keystrokes when a frame lands mid-sequence, so type, read back, and retype. */
export async function typeReliably(field, value) {
  for (let attempt = 1; attempt <= 4; attempt++) {
    await field.click();
    await field.press('ControlOrMeta+a');
    await field.press('Delete');
    await field.pressSequentially(value, { delay: 30 });
    if ((await field.inputValue()) === value) return;
  }
  throw new Error('field did not take the value');
}

/** Signs in through the login screen, unless the profile already holds a session. */
export async function signIn(page, username, password = PASSWORD) {
  const login = page.getByRole('button', { name: /^(Login|Anmelden)$/ });
  await Promise.race([
    login.waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
    page.getByRole('tablist').or(page.getByRole('button', { name: 'Dashboard', exact: true })).first()
      .waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
  ]);
  if (!(await login.count())) return;
  await typeReliably(page.getByRole('textbox', { name: /Username|Benutzername/ }), username);
  await typeReliably(page.getByLabel(/Password|Passwort/), password);
  await login.click();
  await login.waitFor({ state: 'detached', timeout: 60_000 });
  const later = page.getByRole('button', { name: /Set up later|Später einrichten/ });
  await Promise.race([
    later.waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
    page.getByRole('tablist').first().waitFor({ state: 'attached', timeout: 30_000 }).catch(() => {}),
  ]);
  if (await later.count()) await later.click();
}

/** A destination on whichever nav the layout uses: tabs in the bottom bar, buttons in the sidebar.
 *  `name` may be a RegExp, since a destination's label carries its badge count ("Messages, 1"). */
export const nav = (page, name) => {
  const exact = typeof name === 'string';
  return page.getByRole('tab', { name, exact }).or(page.getByRole('button', { name, exact })).first();
};

/**
 * Sets the theme on this device with the trainee app's own switch (Profile →
 * Appearance), from the trainee app's bottom bar. The app takes its theme from
 * the settings row on the device, and waiting for a pull to bring the
 * account's theme proved unreliable, so the capture sets it where the app reads it.
 */
export async function setDeviceTheme(page, theme) {
  await page.getByRole('tab', { name: /^(Profile|Profil)$/ }).click();
  await settle(page, 1500);
  const toggle = page.getByRole('switch', { name: /Dark Mode|Light Mode|Dunkelmodus|Hellmodus/ })
    .or(page.getByRole('checkbox', { name: /Dark Mode|Light Mode|Dunkelmodus|Hellmodus/ })).first();
  for (let i = 0; i < 12 && !(await toggle.count()); i++) {
    const v = page.viewportSize();
    await page.mouse.move(v.width / 2, v.height / 2);
    await page.mouse.wheel(0, 400);
    await page.waitForTimeout(500);
  }
  if ((await toggle.getAttribute('aria-checked')) !== String(theme === 'dark')) {
    await toggle.click();
    await settle(page, 1500);
  }
  if ((await toggle.getAttribute('aria-checked')) !== String(theme === 'dark')) throw new Error(`theme did not change to ${theme}`);
}

/** Lets the page finish its requests, then gives Flutter time to paint. */
export async function settle(page, ms = 1500) {
  await page.waitForLoadState('networkidle').catch(() => {});
  await page.waitForTimeout(ms);
}
