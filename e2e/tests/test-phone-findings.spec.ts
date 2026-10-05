import type { Page, TestInfo } from '@playwright/test';
import {
  enableFlutterSemantics,
  expect,
  navDestination,
  test,
  typeReliably,
  waitForFlutterBoot,
  TRAINEE_CREDENTIALS,
  TRAINER_CREDENTIALS,
} from '../fixtures/flutter';

/**
 * The six findings from the October 2026 test phone, checked in a real
 * browser against the seeded local API. See docs/test-phone-findings-2026-10.md.
 *
 * Everything here runs with a German browser, because four of the six were
 * German-only, and the other two are as visible in German as in English.
 * The fixture's `signIn` knows only the English labels, so this file signs in
 * with its own helper that accepts both.
 *
 * Needs a live API seeded with tools/seed-review-data.mjs, so it is gated on
 * AUDIT=1 like the other signed-in specs.
 */
const AUDIT_ENABLED = !!process.env.AUDIT;
const API = (process.env.E2E_API_URL ?? 'http://127.0.0.1:5080').replace(/\/$/, '');

/** An exercise with no German name, the way the API stores one: `""`. */
const BLANK_EXERCISE = 'Probe Pallof Hold';
const BLANK_WORKOUT = 'Probe Blank German Name';

test.use({ locale: 'de-DE' });
// A sign-in, a first pull and sometimes a wait out of the login rate limit,
// before the check itself: well past the suite's 90 s default.
test.describe.configure({ timeout: 240_000 });
test.skip(!AUDIT_ENABLED, 'needs a seeded API; run with AUDIT=1');

/**
 * The API allows five logins a minute per IP (the "auth" rate limiter), and
 * this file signs in once per test. A 429 is a wait, not a failure.
 */
const LOGIN_WINDOW_MS = 61_000;

async function call(path: string, token: string | null, method = 'GET', body?: unknown) {
  const send = () =>
    fetch(`${API}${path}`, {
      method,
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  let res = await send();
  if (res.status === 429) {
    await new Promise((r) => setTimeout(r, LOGIN_WINDOW_MS));
    res = await send();
  }
  const text = await res.text();
  if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 200)}`);
  return text ? JSON.parse(text) : null;
}

const idOf = (o: { id?: string; Id?: string }) => (o.id ?? o.Id) as string;

/**
 * A custom exercise whose German name is `""`, in a workout scheduled today.
 *
 * The review seed now sends a German name for each of its exercises, so it no
 * longer produces the case finding 2 was about. This puts one back. Idempotent:
 * a re-run must not schedule the probe twice.
 */
test.beforeAll(async () => {
  if (!AUDIT_ENABLED) return;
  const login = await call('/api/auth/login', null, 'POST', TRAINEE_CREDENTIALS);
  const token = login.token as string;
  const workouts = (await call('/api/Workout', token)) as { id?: string; Id?: string; name?: string; Name?: string }[];
  if (workouts.some((w) => (w.name ?? w.Name) === BLANK_WORKOUT)) return;

  const exercise = await call('/api/Exercise/UserExercise', token, 'POST', {
    name: BLANK_EXERCISE,
    description: 'Anti-rotation hold at the cable stack',
    nameDe: '',
    descriptionDe: '',
    type: 0,
    targetMuscleGroups: '6',
    imageUrl: '',
    isCustom: true,
  });
  const workout = await call('/api/Workout', token, 'POST', {
    name: BLANK_WORKOUT,
    description: 'Finding 2 probe',
    difficulty: 1,
    estimatedDurationMinutes: 20,
    isTemplate: false,
  });
  const [slot] = (await call(`/api/Workout/${idOf(workout)}/exercises/batch`, token, 'POST', [
    { exerciseId: idOf(exercise), orderPosition: 0 },
  ])) as { id?: string; Id?: string }[];
  await call(`/api/Workout/exercises/${idOf(slot)}/sets/batch`, token, 'POST', [
    { setNumber: 1, targetReps: '30s', orderPosition: 0 },
  ]);
  const today = new Date();
  today.setUTCHours(12, 0, 0, 0);
  await call('/api/ScheduledWorkout', token, 'POST', {
    workoutId: idOf(workout),
    scheduledDate: today.toISOString(),
    isCompleted: false,
    isSkipped: false,
  });
});

/** Sign in through the login screen, German or English. */
async function signIn(page: Page, credentials: { username: string; password: string }) {
  await page.goto('/');
  await waitForFlutterBoot(page);
  await enableFlutterSemantics(page);

  const login = page.getByRole('button', { name: /^(Anmelden|Login)$/ });
  await login.waitFor({ state: 'attached', timeout: 60_000 });
  await typeReliably(page.getByRole('textbox', { name: /^(Benutzername|Username)$/ }), credentials.username);
  await typeReliably(page.getByLabel(/^(Passwort|Password)$/), credentials.password);
  for (let attempt = 0; ; attempt++) {
    const answer = page.waitForResponse((r) => r.url().includes('/api/auth/login'), { timeout: 60_000 });
    await login.click();
    if ((await answer).status() !== 429 || attempt === 2) break;
    await page.waitForTimeout(LOGIN_WINDOW_MS);
  }
  await login.waitFor({ state: 'detached', timeout: 60_000 });

  const later = page.getByRole('button', { name: /^(Später einrichten|Set up later)$/ });
  await Promise.race([
    later.waitFor({ state: 'attached', timeout: 60_000 }).catch(() => {}),
    page.getByRole('tablist').first().waitFor({ state: 'attached', timeout: 60_000 }).catch(() => {}),
  ]);
  if (await later.count()) await later.click();
  await page
    .getByRole('tablist')
    .or(page.getByRole('button', { name: /Kundenplätzen belegt/ }))
    .first()
    .waitFor({ state: 'attached', timeout: 60_000 });
}

/** The trainee app, with the first pull landed. */
async function signInTrainee(page: Page) {
  await signIn(page, TRAINEE_CREDENTIALS);
  // The pull is what fills the diary and the schedule. Wait for its answer
  // rather than a fixed time.
  await page
    .waitForResponse((r) => r.url().includes('/api/Sync/changes') && r.ok(), { timeout: 60_000 })
    .catch(() => {});
  await page.waitForTimeout(3_000);
}

/**
 * The commonest colour inside [box], read from rendered pixels.
 *
 * A filled button is mostly its fill, so the mode is the fill, whatever the
 * label on top of it is. Read in the page, like `detectTheme` in tools/audit.ts.
 */
async function dominantColour(page: Page, box: { x: number; y: number; width: number; height: number }) {
  const shot = await page.screenshot({ clip: box });
  return page.evaluate(async (b64: string) => {
    const img = new Image();
    img.src = `data:image/png;base64,${b64}`;
    await img.decode();
    const c = document.createElement('canvas');
    c.width = img.width;
    c.height = img.height;
    const ctx = c.getContext('2d')!;
    ctx.drawImage(img, 0, 0);
    const d = ctx.getImageData(0, 0, img.width, img.height).data;
    const counts = new Map<string, number>();
    for (let i = 0; i < d.length; i += 4) {
      const key = `${d[i]},${d[i + 1]},${d[i + 2]}`;
      counts.set(key, (counts.get(key) ?? 0) + 1);
    }
    const [top] = [...counts.entries()].sort((a, b) => b[1] - a[1]);
    return top[0].split(',').map(Number) as [number, number, number];
  }, shot.toString('base64'));
}

function contrastWithWhite([r, g, b]: [number, number, number]) {
  const lin = (v: number) => {
    const s = v / 255;
    return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
  };
  const l = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
  return 1.05 / (l + 0.05);
}

const onlyOn = (testInfo: TestInfo, project: string) =>
  test.skip(testInfo.project.name !== project, `runs on ${project} only`);

test.describe('test-phone findings', () => {
  test('1. the exercise catalogue is German, not word-swapped English', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);
    await navDestination(page, 'Fitnessstudio').click();
    await page.getByRole('button', { name: 'Übungen verwalten' }).click();

    const search = page.getByRole('textbox', { name: /Übungen suchen/ });
    await typeReliably(search, 'Bankdrücken mit Langhantel');
    const bench = page.getByRole('button', { name: /^Bankdrücken mit Langhantel \(mittlerer Griff\)/ });
    await expect(bench).toBeVisible();
    // Name and description are one accessible name: "<name>\n<description>".
    await expect(bench).toHaveAccessibleName(/Leg dich auf eine Flachbank\./);
    // The v1 word swap left English grammar around German nouns.
    await expect(bench).not.toHaveAccessibleName(/Flachbank Bank/);
    await expect(bench).not.toHaveAccessibleName(/\b(the|your|with)\b/);
    await testInfo.attach('catalogue', { body: await page.screenshot(), contentType: 'image/png' });
  });

  test('2. an exercise whose German name is "" shows its English name', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);
    await navDestination(page, 'Fitnessstudio').click();

    const probe = page.getByRole('group', { name: new RegExp(BLANK_WORKOUT) });
    await probe.getByRole('button', { name: 'Training starten' }).click();
    // Before the fix a German phone drew this exercise with no name at all.
    // Name and description share one text node: "<name>\n<description>".
    await expect(page.getByText(new RegExp(`^${BLANK_EXERCISE}\\b`))).toBeVisible();
    await testInfo.attach('blank-name', { body: await page.screenshot(), contentType: 'image/png' });
  });

  test('3. white on orange clears AA in the dark theme', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);

    // Switch the app to dark. The seed asks for dark, but a fresh browser
    // pushes its own default settings before it pulls (see the doc), so the
    // switch is the reliable way there.
    await navDestination(page, 'Profil').click();
    const themeSwitch = page.getByRole('switch', { name: /^(Hellmodus|Dunkelmodus)$/ });
    if ((await themeSwitch.getAttribute('aria-label')) === 'Hellmodus' || (await themeSwitch.textContent())?.includes('Hellmodus')) {
      await themeSwitch.click();
    }
    await expect(page.getByRole('switch', { name: 'Dunkelmodus' })).toBeVisible();

    // A FilledButton: "Training starten" on today's session.
    await navDestination(page, 'Fitnessstudio').click();
    const start = page.getByRole('group', { name: /Upper A/ }).getByRole('button', { name: 'Training starten' });
    const startBox = (await start.boundingBox())!;
    const startFill = await dominantColour(page, startBox);

    // The FAB: "Schnell hinzufügen" on the dashboard.
    await navDestination(page, 'Übersicht').click();
    const fab = page.getByRole('button', { name: 'Schnell hinzufügen' });
    const fabBox = (await fab.boundingBox())!;
    // The inner square of a round FAB, clear of the page behind its corners.
    const fabFill = await dominantColour(page, {
      x: fabBox.x + fabBox.width / 4,
      y: fabBox.y + fabBox.height / 4,
      width: fabBox.width / 2,
      height: fabBox.height / 2,
    });

    testInfo.annotations.push({ type: 'fill', description: `button ${startFill}, FAB ${fabFill}` });
    for (const fill of [startFill, fabFill]) {
      expect(contrastWithWhite(fill), `white on rgb(${fill})`).toBeGreaterThanOrEqual(4.5);
    }
    await testInfo.attach('dark', { body: await page.screenshot(), contentType: 'image/png' });
  });

  test('4. the Food tab edit and delete buttons are at least 44x44', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);
    await navDestination(page, 'Essen').click();

    const buttons = page.getByRole('button', { name: / (bearbeiten|löschen)$/ });
    await expect(buttons.first()).toBeVisible();
    const count = await buttons.count();
    expect(count).toBeGreaterThan(0);
    for (let i = 0; i < count; i++) {
      const name = await buttons.nth(i).getAttribute('aria-label') ?? `#${i}`;
      const box = (await buttons.nth(i).boundingBox())!;
      expect(box.width, `${name} width`).toBeGreaterThanOrEqual(44);
      expect(box.height, `${name} height`).toBeGreaterThanOrEqual(44);
    }
  });

  test('5. the free plan is "Kostenlos" in German', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-desktop');
    await signIn(page, TRAINER_CREDENTIALS);

    const chip = page.getByRole('button', { name: /Kundenplätzen belegt/ });
    await expect(chip).toHaveAccessibleName(/Tarif: Kostenlos\./);
    await chip.click();
    await expect(page.getByText('Tarif: Kostenlos', { exact: true })).toBeVisible();
    await expect(page.getByText(/Tarif Free/)).toHaveCount(0);
    await testInfo.attach('plan', { body: await page.screenshot(), contentType: 'image/png' });
  });

  test('6. the weight field speaks German', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);
    await navDestination(page, 'Fitnessstudio').click();
    await page.getByRole('group', { name: /Upper A/ }).getByRole('button', { name: 'Training starten' }).click();

    // A weight typed with a comma, on set 1. (That it is stored as 82.5 is
    // checked by weight_format_test.dart's round trip; a reload here does
    // not bring the session back to read it from.)
    const weight = page.getByRole('textbox', { name: /^Gewicht/ });
    await typeReliably(weight, '82,5');
    await page.getByRole('button', { name: 'Nächster Satz' }).click();
    // Finishing a set opens the rest timer as a modal sheet over the form.
    // Tap the backdrop above it to close it.
    await page.waitForTimeout(1_500);
    await page.mouse.click(195, 120);
    await page.waitForTimeout(1_000);

    // Set 2 is empty, so its field shows the hint, which is part of the
    // field's accessible name: "Gewicht\n0,0". It used to be a fixed '0.0'.
    const next = page.getByRole('textbox', { name: /^Gewicht/ });
    await expect(next).toHaveValue('');
    await expect(next).toHaveAccessibleName(/0,0/);
    await expect(next).not.toHaveAccessibleName(/0\.0/);

    await testInfo.attach('weight', { body: await page.screenshot(), contentType: 'image/png' });
  });

  test('7. a browser sign-in syncs at all', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    // SyncLease made its token with Random().nextInt(1 << 32). Compiled to
    // JavaScript, 1 << 32 is 0, nextInt(0) throws, and the sync's silent catch
    // swallowed it: no browser ever pushed or pulled. Only a browser can see
    // this -- on the Dart VM every test passed. See §7 of the doc.
    const pulled = page.waitForResponse((r) => r.url().includes('/api/Sync/changes'), { timeout: 90_000 });
    await signIn(page, TRAINEE_CREDENTIALS);
    expect((await pulled).ok()).toBe(true);

    // And what it pulled is on screen: the seeded diary, not an empty day.
    await navDestination(page, 'Essen').click();
    await expect(page.getByRole('button', { name: 'Rolled Oats bearbeiten' })).toBeVisible();
  });
});
