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
 * a re-run must not schedule the probe twice, and a run on a later day must
 * still find it scheduled today. (It used to return as soon as the workout
 * existed, so finding 2's check passed on the day the probe was made and
 * failed on every day after.)
 */
test.beforeAll(async () => {
  if (!AUDIT_ENABLED) return;
  const login = await call('/api/auth/login', null, 'POST', TRAINEE_CREDENTIALS);
  const token = login.token as string;
  const today = new Date();
  today.setUTCHours(12, 0, 0, 0);
  // With a plan active the Gym tab lists only that plan's sessions, so the
  // probe's session belongs to it, as the seed's do. An unlinked one is on
  // the server and never on screen.
  type Plan = { id?: string; Id?: string; isActive?: boolean; IsActive?: boolean };
  const plans = (await call('/api/WorkoutPlan', token)) as Plan[];
  const active = plans.find((p) => p.isActive ?? p.IsActive);
  const planId = active ? idOf(active) : null;
  const session = (workoutId: string) => ({
    workoutId,
    workoutPlanId: planId ?? undefined,
    scheduledDate: today.toISOString(),
    isCompleted: false,
    isSkipped: false,
  });
  const scheduleToday = (workoutId: string) => call('/api/ScheduledWorkout', token, 'POST', session(workoutId));

  const workouts = (await call('/api/Workout', token)) as { id?: string; Id?: string; name?: string; Name?: string }[];
  const probe = workouts.find((w) => (w.name ?? w.Name) === BLANK_WORKOUT);
  if (probe) {
    type Session = {
      id?: string; Id?: string;
      workoutId?: string; WorkoutId?: string;
      workoutPlanId?: string | null; WorkoutPlanId?: string | null;
      scheduledDate?: string; ScheduledDate?: string;
    };
    const sessions = (await call('/api/ScheduledWorkout', token)) as Session[];
    const day = today.toISOString().slice(0, 10);
    const todays = sessions.find(
      (s) =>
        (s.workoutId ?? s.WorkoutId) === idOf(probe) &&
        String(s.scheduledDate ?? s.ScheduledDate).slice(0, 10) === day,
    );
    if (!todays) {
      await scheduleToday(idOf(probe));
    } else if ((todays.workoutPlanId ?? todays.WorkoutPlanId ?? null) !== planId) {
      // A create would not do: the API answers one for a workout and day it
      // already has with that session, as it was. Move it into the plan.
      await call(`/api/ScheduledWorkout/${idOf(todays)}`, token, 'PUT', session(idOf(probe)));
    }
    return;
  }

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
  await scheduleToday(idOf(workout));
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

/**
 * Every string the semantics tree exposes: text content and `aria-label`s.
 * Flutter merges a card's or a list item's text into one label on the node,
 * which `getByText` doesn't search ("Satz 1" sits inside "Bankdrücken …
 * Satz 1 Keine Vordaten …"; the macro split inside a progress bar's name).
 */
async function semanticsText(page: Page) {
  return page.evaluate(() =>
    [...document.querySelectorAll('flt-semantics, [aria-label]')]
      .map((e) => `${e.getAttribute('aria-label') ?? ''} ${e.textContent ?? ''}`)
      .join('\n'),
  );
}

const onlyOn = (testInfo: TestInfo, project: string) =>
  test.skip(testInfo.project.name !== project, `runs on ${project} only`);

test.describe('test-phone findings', () => {
  test('1. the exercise catalogue is German, not word-swapped English', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);
    await navDestination(page, 'Training').click();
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
    await navDestination(page, 'Training').click();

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

    // The seed asks for dark, and a fresh browser has to arrive at it by
    // itself. Until schema 46 it didn't: the first pull filled the settings
    // in without the theme, and the push that write woke sent the default
    // light back over the account's dark (§7 of the doc). So: no switch here.
    await navDestination(page, 'Profil').click();
    await expect(page.getByRole('switch', { name: 'Dunkelmodus' })).toBeVisible({ timeout: 30_000 });

    // A FilledButton: "Training starten" on today's session.
    await navDestination(page, 'Training').click();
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

    // And the server still holds dark once the push after the pull has had
    // its chance: the scheduler sends ten seconds after a write.
    await page.waitForTimeout(15_000);
    const login = await call('/api/auth/login', null, 'POST', TRAINEE_CREDENTIALS);
    const settings = await call('/api/UserSettings', login.token as string);
    expect(settings.themeMode ?? settings.ThemeMode).toBe('dark');
    expect(settings.dailyCalorieGoal ?? settings.DailyCalorieGoal).toBe(2900);
  });

  test('4. the Food tab edit and delete buttons are at least 44x44', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);
    await navDestination(page, 'Essen').click();

    const buttons = page.getByRole('button', { name: / (bearbeiten|löschen)$/ });
    await expect(buttons.first()).toBeVisible();
    // Flutter clips a semantics node to what its scroll view shows, so a row
    // running under the nav bar measures only its visible sliver (8.5 px once
    // the summary card grew). Every row is the same widget, FoodEntryTile, so
    // the rows wholly above the bar stand for the rest.
    const navTop = (await navDestination(page, 'Essen').boundingBox())!.y;
    let measured = 0;
    for (let i = 0; i < (await buttons.count()); i++) {
      const name = (await buttons.nth(i).getAttribute('aria-label')) ?? `#${i}`;
      const box = (await buttons.nth(i).boundingBox())!;
      if (box.y + box.height >= navTop - 16) continue;
      expect(box.width, `${name} width`).toBeGreaterThanOrEqual(44);
      expect(box.height, `${name} height`).toBeGreaterThanOrEqual(44);
      measured++;
    }
    expect(measured, 'buttons wholly on screen').toBeGreaterThanOrEqual(2);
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
    await navDestination(page, 'Training').click();
    await page.getByRole('group', { name: /Upper A/ }).getByRole('button', { name: 'Training starten' }).click();

    // Set 1, labelled in German now ("Set 1" before §7's fixes).
    // One text node holds the exercise, its description and the set label.
    await expect.poll(() => semanticsText(page)).toMatch(/\bSatz 1\b/);
    expect(await semanticsText(page)).not.toMatch(/\bSet 1\b/);

    // A weight typed with a comma, and reps typed straight before "Nächster
    // Satz". The reps used to reach the server empty: the step switched the
    // inputs to set 2 with the field still focused, and saved nothing itself.
    const weight = page.getByRole('textbox', { name: /^Gewicht/ });
    await typeReliably(weight, '82,5');
    // The reps field used to sit under the bottom action panel at this,
    // the first scroll position, with only its top edge showing; a click on
    // that edge gave the DOM input focus without Flutter opening an editing
    // session, which is where the first run's empty reps came from (§8.2).
    // Weight and reps now share a row above the panel: both whole, no
    // scrolling (docs/trainee-screens-audit-2026-10.md).
    const panelTop = (await page.getByRole('button', { name: 'Nächster Satz' }).boundingBox())!.y;
    for (const field of [weight, page.getByRole('textbox', { name: /^Wiederholungen/ })]) {
      const box = (await field.boundingBox())!;
      expect(box.height, 'field fully drawn, not clipped by the panel').toBeGreaterThanOrEqual(44);
      expect(box.y + box.height, 'field ends above the panel').toBeLessThanOrEqual(panelTop);
    }
    await typeReliably(page.getByRole('textbox', { name: /^Wiederholungen/ }), '8');
    await page.getByRole('button', { name: 'Nächster Satz' }).click();
    // Finishing a set opens the rest timer as a modal sheet over the form.
    await expect.poll(() => semanticsText(page)).toMatch(/Pausentimer/);
    expect(await semanticsText(page)).not.toMatch(/Rest Timer/);
    // Its buttons use the timer's own keys: "Starten", where the generic
    // `start` key's German value is the English "Start".
    await expect(page.getByRole('button', { name: 'Starten' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Start', exact: true })).toHaveCount(0);
    await testInfo.attach('rest-timer', { body: await page.screenshot(), contentType: 'image/png' });
    // Tap the backdrop above it to close it.
    await page.mouse.click(195, 120);
    await page.waitForTimeout(1_000);

    // Set 2 is empty, so its field shows the hint, which is part of the
    // field's accessible name: "Gewicht\n0,0". It used to be a fixed '0.0'.
    const next = page.getByRole('textbox', { name: /^Gewicht/ });
    await expect(next).toHaveValue('');
    await expect(next).toHaveAccessibleName(/0,0/);
    await expect(next).not.toHaveAccessibleName(/0\.0/);

    // The server ends up with set 1 as typed: 82.5 kg, 8 reps.
    const login = await call('/api/auth/login', null, 'POST', TRAINEE_CREDENTIALS);
    const loggedSets = async () => {
      const sessions = (await call('/api/ScheduledWorkout', login.token as string)) as any[];
      return sessions
        .flatMap((sw) => sw.exercises ?? [])
        .flatMap((e) => e.sets ?? [])
        .filter((set) => set.weight === 82.5)
        .map((set) => set.reps);
    };
    await expect.poll(loggedSets, { timeout: 60_000, intervals: [2_000] }).toContain(8);

    await testInfo.attach('weight', { body: await page.screenshot(), contentType: 'image/png' });
  });

  test('8. the Gym tab\'s buttons are at least 44 px tall', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);
    await navDestination(page, 'Training').click();

    // The day switcher and the month header set compact density on each
    // button, which took 8 px off the theme's 44 px minimum.
    const dayButtons = [
      page.getByRole('button', { name: 'Vorheriger Tag' }),
      page.getByRole('button', { name: 'Heute' }),
      page.getByRole('button', { name: 'Nächster Tag' }),
    ];
    for (const b of dayButtons) {
      const box = (await b.first().boundingBox())!;
      expect(box.height, `${await b.first().getAttribute('aria-label')} height`).toBeGreaterThanOrEqual(44);
    }

    await page.getByRole('button', { name: 'Übungen verwalten' }).click();
    const edit = page.getByRole('button', { name: 'Übung bearbeiten' }).first();
    await expect(edit).toBeVisible();
    const box = (await edit.boundingBox())!;
    expect(box.height, 'Übung bearbeiten height').toBeGreaterThanOrEqual(44);
    expect(box.width, 'Übung bearbeiten width').toBeGreaterThanOrEqual(44);
  });

  test('9. the dashboard and the Food tab read German numbers and names', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);

    // The seeded goal, not the default 2,000 the dashboard used to keep on
    // screen until the next launch, and a weight with a decimal comma.
    await expect.poll(() => semanticsText(page), { timeout: 30_000 }).toMatch(/\/ 2\.?900\b/);
    // The weight card's text is merged into the card's one node: "… 96,1 kg …".
    await expect.poll(() => semanticsText(page)).toMatch(/\d+,\d kg/);
    expect(await semanticsText(page)).not.toMatch(/\d+\.\d kg/);
    await testInfo.attach('dashboard', { body: await page.screenshot(), contentType: 'image/png' });

    await navDestination(page, 'Essen').click();
    await expect(page.getByRole('button', { name: 'Lebensmittel zu Frühstück hinzufügen' })).toBeVisible();
    await expect(page.getByRole('button', { name: /zu Breakfast hinzufügen/ })).toHaveCount(0);
    // The macro split: "8,4 %" (German sets a space before the sign), never
    // "8.4%".
    await expect.poll(() => semanticsText(page)).toMatch(/\d+,\d\s?%/);
    expect(await semanticsText(page)).not.toMatch(/\d+\.\d\s?%/);
    await testInfo.attach('food', { body: await page.screenshot(), contentType: 'image/png' });
  });

  test('10. the Gym tab: German date, no debug button, named calendar days', async ({ page }, testInfo) => {
    onlyOn(testInfo, 'chromium-mobile');
    await signInTrainee(page);
    await navDestination(page, 'Training').click();
    await page.waitForTimeout(1_000);

    // The day header was ISO (2026-10-06); it is the short German date now,
    // "Di., 6.10.", which fits beside the arrows at 360 dp.
    const text = await semanticsText(page);
    expect(text).not.toMatch(/\b\d{4}-\d{2}-\d{2}\b/);
    // The date names the date bar's group.
    const header = page.getByRole('group', { name: /^\w{2}\., \d{1,2}\.\d{1,2}\.$/ });
    await expect(header).toBeVisible();
    await expect(page.getByRole('button', { name: /\(Debug\)/ })).toHaveCount(0);

    // Open the month calendar by its header (left of the day buttons). Each
    // day was a bare "15" with no role; it is now a button with its date.
    const box = (await header.boundingBox())!;
    await page.mouse.click(box.x + 40, box.y + box.height / 2);
    await page.waitForTimeout(1_000);
    const days = page.getByRole('button', { name: /^\w+, \d{1,2}\. \w+ \d{4}/ });
    expect(await days.count()).toBeGreaterThanOrEqual(28);
    await testInfo.attach('gym-calendar', { body: await page.screenshot(), contentType: 'image/png' });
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
