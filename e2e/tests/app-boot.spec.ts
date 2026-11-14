import { test, expect, consoleErrorsOf } from '../fixtures/flutter';

// The origins a booted app may talk to besides its own: the API it was built for.
// docs/legal-compliance-eu-de.md section 4 -- any other host gets the visitor's IP
// address before they have consented to anything, which is what this guards.
const API_ORIGINS = [
  'https://fittracker-api-soav3zyeaa-ey.a.run.app', // the default FORGE_API_URL
  'http://127.0.0.1:5080', // a local API (e2e/README.md)
  ...(process.env.E2E_API_ORIGIN ? [process.env.E2E_API_ORIGIN] : []),
];

// The web bundle is how the Trainer Console ships. These tests assert the two
// things that have to be true before any console test is worth writing: the
// engine boots, and a signed-out visitor lands on login rather than the
// consumer welcome pitch.
//
// Everything is queried by ARIA role and accessible name, because that is the
// only surface a canvas-rendered Flutter app exposes to a browser. See
// ../fixtures/flutter.ts.

test.describe('web bundle boot', () => {
  test('renders the sign-in screen with a usable semantics tree', async ({ appPage }) => {
    await expect(appPage.getByText('ForgeForm').first()).toBeVisible();
    await expect(appPage.getByText('Welcome back')).toBeVisible();

    await expect(appPage.getByRole('textbox', { name: 'Username' })).toBeVisible();
    // Not getByRole('textbox') — Flutter renders an obscured field as
    // <input type="password">, which has no implicit ARIA role at all. The
    // accessible name is the only handle it has.
    await expect(appPage.getByLabel('Password')).toBeVisible();

    await expect(appPage.getByRole('button', { name: 'Login' })).toBeVisible();
    await expect(appPage.getByRole('button', { name: 'Register' })).toBeVisible();
    await expect(appPage.getByRole('button', { name: 'Forgot password?' })).toBeVisible();
  });

  test('sends a signed-out visitor to login, not the welcome screen', async ({ appPage }) => {
    // CLAUDE.md, "Web support": pre-auth collects nothing — WelcomeScreen on
    // mobile, straight to login on web. The rule is a platform check
    // (`kIsWeb`), not a viewport check, so it must hold at 390px too; both
    // Playwright projects run this.
    await expect(appPage.getByRole('textbox', { name: 'Username' })).toBeVisible();
    await expect(appPage.getByText('Your personal fitness companion')).toHaveCount(0);
    await expect(appPage.getByRole('button', { name: 'Create account' })).toHaveCount(0);
  });

  test('boots without throwing', async ({ appPage }) => {
    // Failed network calls to the API are expected here — nothing is signed in
    // and no backend is running — so only genuine JS/Dart exceptions count.
    const fatal = consoleErrorsOf(appPage).filter((line) => {
      // purchases_flutter's web plugin tries to import a script from a CDN at
      // startup. The page's Content-Security-Policy refuses it, so the request never
      // leaves the browser; the refusal is logged and is not a failure. Only
      // premium paths are dead, and premium is not sold in a browser.
      if (/purchases-js-hybrid-mappings|cdn\.jsdelivr\.net/.test(line)) return false;
      return /Uncaught|Unhandled|Assertion failed|TypeError|RangeError/i.test(line);
    });
    expect(fatal, `Unexpected errors during boot:\n${fatal.join('\n')}`).toEqual([]);
  });
});

test.describe('third parties', () => {
  test('contacts no host but its own origin and its API while booting', async ({ page, baseURL }) => {
    // Listeners first: the fonts and the plugin script are requested during boot.
    const origins = new Set<string>();
    const ownOrigin = new URL(baseURL!).origin;
    page.on('request', (request) => {
      if (!/^https?:/.test(request.url())) return; // data:, blob:
      origins.add(new URL(request.url()).origin);
    });
    // A request the browser refuses (the page's CSP) is still announced here but
    // never reaches the network, so it is not a disclosure.
    const refused = new Set<string>();
    page.on('requestfailed', (request) => {
      if (/csp/i.test(request.failure()?.errorText ?? '')) {
        refused.add(new URL(request.url()).origin);
      }
    });

    await page.goto('/');
    await page.locator('flutter-view').waitFor({ state: 'attached', timeout: 60_000 });
    await page.locator('flt-semantics-placeholder').waitFor({ state: 'attached', timeout: 60_000 });
    // Give the engine's deferred requests (fallback fonts, plugin scripts) time to start.
    await page.waitForTimeout(3_000);

    const foreign = [...origins].filter(
      (origin) => origin !== ownOrigin && !API_ORIGINS.includes(origin) && !refused.has(origin),
    );
    expect(foreign, `The bundle contacted third parties at boot: ${foreign.join(', ')}`).toEqual([]);
  });
});

test.describe('content security policy', () => {
  // A policy that is too strict fails silently: the browser refuses a font, a worker or
  // a wasm module and the app just looks broken. docs/security-low-findings-infra.md §6.
  test('boots and reaches login with no CSP violation but the one it is for', async ({ page }) => {
    // Recorded in the page itself, from before its first script, so nothing is missed.
    await page.addInitScript(() => {
      const seen: string[] = [];
      (window as unknown as { __cspViolations: string[] }).__cspViolations = seen;
      document.addEventListener('securitypolicyviolation', (e) =>
        seen.push(`${e.effectiveDirective} ${e.blockedURI}`),
      );
    });
    await page.goto('/');
    await page.locator('flt-semantics-placeholder').waitFor({ state: 'attached', timeout: 60_000 });
    await page.waitForTimeout(3_000);

    const violations = (await page.evaluate(() =>
      (window as unknown as { __cspViolations: string[] }).__cspViolations,
    ))
      // purchases_flutter's CDN import: refusing it is the point (§17.1 of the legal doc).
      .filter((v) => !/cdn\.jsdelivr\.net/.test(v));
    expect(violations, `CSP refused what the app needed:\n${violations.join('\n')}`).toEqual([]);
  });

  test('serves the production policy and lets a picked file be read back', async ({ page }) => {
    // A picked photo or video is an object URL the app reads with XHR
    // (image_picker_for_web via cross_file). connect-src without blob: refused it,
    // so progress photos and chat media failed in the browser only.
    const response = await page.goto('/');
    expect(response?.headers()['content-security-policy'] ?? '').toContain('connect-src');
    await page.locator('flutter-view').waitFor({ state: 'attached', timeout: 60_000 });
    const bytes = await page.evaluate(
      () =>
        new Promise<number>((done, fail) => {
          const url = URL.createObjectURL(new Blob([new Uint8Array([1, 2, 3])]));
          const xhr = new XMLHttpRequest();
          xhr.open('get', url);
          xhr.responseType = 'arraybuffer';
          xhr.onload = () => done((xhr.response as ArrayBuffer).byteLength);
          xhr.onerror = () => fail(new Error('blob read refused'));
          xhr.send();
        }),
    );
    expect(bytes).toBe(3);
  });

  test('keeps an injected inline script and a foreign script from running', async ({ page }) => {
    await page.goto('/');
    await page.locator('flutter-view').waitFor({ state: 'attached', timeout: 60_000 });
    const ran = await page.evaluate(async () => {
      const w = window as unknown as { __injected?: boolean };
      const inline = document.createElement('script');
      inline.textContent = 'window.__injected = true';
      document.head.appendChild(inline);
      const foreign = document.createElement('script');
      foreign.src = 'https://example.com/x.js';
      const refused = new Promise<boolean>((resolve) => {
        foreign.onerror = () => resolve(true);
        foreign.onload = () => resolve(false);
      });
      document.head.appendChild(foreign);
      return { inline: w.__injected === true, foreignRefused: await refused };
    });
    expect(ran).toEqual({ inline: false, foreignRefused: true });
  });
});

test.describe('hosting contract', () => {
  test('rewrites an unknown deep link to the app shell', async ({ page }) => {
    // Whatever host serves this bundle has to rewrite unknown paths to
    // /index.html or a refresh on a deep link 404s. tools/serve-web.mjs
    // implements that rule; this test is what keeps it honest.
    const response = await page.goto('/trainer/clients/42');
    expect(response?.status()).toBe(200);
    await expect(page.locator('flutter-view')).toBeAttached({ timeout: 60_000 });
  });

  test('serves every icon the web manifest names', async ({ page }) => {
    // The manifest once named four icons that were never in the repo: an installed
    // console got a stand-in icon and nothing failed. docs/web-hosting-dokploy.md §12.
    const manifest = await page.request.get('/manifest.json');
    expect(manifest.status()).toBe(200);
    const { icons } = await manifest.json();
    expect(icons.length).toBeGreaterThan(0);
    for (const icon of icons) {
      const response = await page.request.get(`/${icon.src}`);
      expect(response.status(), icon.src).toBe(200);
      // The deep-link rewrite answers a miss with index.html and a 200; the type tells them apart.
      expect(response.headers()['content-type'], icon.src).toMatch(/^image\//);
    }
  });

  test('still 404s a missing asset', async ({ page }) => {
    // The rewrite must not swallow asset misses — a font URL that silently
    // returns HTML fails somewhere far from the cause.
    const response = await page.goto('/assets/does-not-exist.png');
    expect(response?.status()).toBe(404);
  });
});
