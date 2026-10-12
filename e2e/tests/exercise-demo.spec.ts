import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import type { APIRequestContext, Page, Request, Response } from '@playwright/test';

import {
  expect,
  navDestination,
  test,
  typeReliably,
  signIn,
  TRAINEE_CREDENTIALS,
  TRAINER_CREDENTIALS,
  enableFlutterSemantics,
  waitForFlutterBoot,
} from '../fixtures/flutter';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const FIXTURES = path.join(__dirname, '..', 'fixtures');
const SQUAT = path.join(FIXTURES, 'demo-squat.mp4'); // 3 s, 320x180, VP9 in MP4
const SQUAT_AGAIN = path.join(FIXTURES, 'demo-squat-replacement.mp4'); // 4 s
const TOO_LONG = path.join(FIXTURES, 'demo-too-long.mp4'); // 40 s

const API = process.env.E2E_API_URL ?? 'http://127.0.0.1:5080';

const ARB = '../fittnes_tracker/lib/l10n';
const arb = {
  en: JSON.parse(readFileSync(path.join(ARB, 'intl_en.arb'), 'utf8')) as Record<string, string>,
  de: JSON.parse(readFileSync(path.join(ARB, 'intl_de.arb'), 'utf8')) as Record<string, string>,
};

/**
 * Trainer demo videos, in a real browser (docs/exercise-demo-videos.md §9).
 *
 * The unit and widget tests run every state of the editor against fakes. What
 * they cannot reach is the part that only a browser has: the file chooser, a
 * `Stream` request body through the Fetch API (which forbids a `Content-Length`
 * header), media_kit opening a real file in a `<video>` element to learn how
 * long it is, and the real font, which is what decides whether a German label
 * wraps. Chat's worst bugs all lived there (docs/chat-attachments.md §15).
 *
 * Needs a running API behind the served bundle, a database seeded by
 * `tools/seed-review-data.mjs`, and two things the API has no endpoint for, so
 * they are set in the database by hand -- see e2e/README.md, "Demo videos":
 *   1. nina.brandt on a paid plan (a Free trainer is, correctly, locked out);
 *   2. one built-in exercise named "Back Squat" (the catalogue is seeded
 *      outside this repository).
 * Skipped without E2E_API=1, same gate as chat-attachments.spec.ts.
 */
const API_ENABLED = !!process.env.E2E_API;

type Json = Record<string, any>;

async function login(request: APIRequestContext, creds: { username: string; password: string }): Promise<string> {
  for (let attempt = 0; attempt < 3; attempt++) {
    const res = await request.post(`${API}/api/auth/login`, { data: creds });
    // Auth allows five requests a minute; a 429 reads much like a wrong password.
    if (res.status() === 429) {
      await new Promise((r) => setTimeout(r, 62_000));
      continue;
    }
    expect(res.status(), `login as ${creds.username}`).toBe(200);
    return ((await res.json()) as Json).token as string;
  }
  throw new Error('rate limited three times in a row');
}

const auth = (token: string) => ({ Authorization: `Bearer ${token}` });

/**
 * Gets the account into the state the test starts from, through the API only:
 * robert's plan has a day, "Demo Day", with the built-in Back Squat in it, and
 * the trainer has no demo for it yet.
 */
async function arrange(request: APIRequestContext, token: string): Promise<{ squatId: string; clientId: string }> {
  const headers = auth(token);
  const get = async (p: string) => {
    const res = await request.get(`${API}${p}`, { headers });
    expect(res.status(), p).toBe(200);
    return (await res.json()) as any;
  };

  const roster = (await get('/api/TrainerConsole/roster')) as Json[];
  const robert = roster.find((r) => /robert/i.test(r.clientName ?? r.name ?? ''));
  expect(robert, 'robert.meyer is on nina.brandt\'s roster').toBeTruthy();
  const clientId = robert!.clientId as string;

  const library = (await get(`/api/TrainerConsole/${clientId}/exercises`)) as Json[];
  // The seed gives robert a Back Squat of his own, which correctly has no demo
  // slot (`mediaExerciseId` null: nothing a trainer could hang a video from).
  // The built-in is the one that is filed under itself.
  const squat = library.find((e) => e.name === 'Back Squat' && !e.isTrainerOwned && e.mediaExerciseId === e.id);
  test.skip(!squat, 'no built-in "Back Squat" in the database: see e2e/README.md, "Demo videos"');
  const squatId = squat!.id as string;
  const clients = library.filter((e) => e.name === 'Back Squat' && e.id !== squatId);
  for (const own of clients) {
    expect(own.mediaExerciseId, 'a client\'s own exercise has nowhere to file a demo').toBeNull();
  }

  const licence = await get('/api/TrainerLicence/me');
  test.skip(
    licence.tier === 'Free' || licence.tier === 0,
    'nina.brandt is on the Free plan: see e2e/README.md, "Demo videos"',
  );

  const workouts = (await get(`/api/TrainerConsole/${clientId}/workouts`)) as Json[];
  // A "Demo Day" left holding some other Back Squat (the client's own) has
  // nowhere to hang a demo from, so it is replaced rather than trusted.
  for (const w of workouts.filter((x) => x.name === 'Demo Day')) {
    if (!(w.exercises ?? []).some((e: Json) => e.exerciseId === squatId)) {
      const gone = await request.delete(`${API}/api/TrainerConsole/${clientId}/workouts/${w.id}`, { headers });
      expect(gone.status(), await gone.text()).toBeLessThan(300);
    }
  }
  const remaining = (await get(`/api/TrainerConsole/${clientId}/workouts`)) as Json[];
  if (!remaining.some((w) => w.name === 'Demo Day')) {
    const summary = await get(`/api/TrainerConsole/${clientId}/workout-summary`);
    const created = await request.post(`${API}/api/TrainerConsole/${clientId}/workouts`, {
      headers,
      data: {
        name: 'Demo Day',
        difficulty: 1,
        estimatedDurationMinutes: 45,
        planId: summary.currentPlan?.id ?? null,
        exercises: [{ exerciseId: squatId, targetReps: ['8', '8', '8'] }],
      },
    });
    expect(created.status(), await created.text()).toBe(200);
  }

  // A clean start: no demo for the squat.
  for (const m of (await get('/api/exercise-media/mine')) as Json[]) {
    if (m.exerciseId === squatId) {
      const gone = await request.delete(`${API}/api/exercise-media/${m.id}`, { headers });
      expect(gone.status()).toBe(204);
    }
  }
  return { squatId, clientId };
}

/** What the page sent to the demo-video API, in order. */
function watchDemoTraffic(page: Page) {
  const seen: { method: string; url: string; status?: number; body?: string; contentType?: string }[] = [];
  page.on('request', (req: Request) => {
    if (!/exercise-media/.test(req.url())) return;
    seen.push({
      method: req.method(),
      url: req.url(),
      body: req.postData() ?? undefined,
      contentType: req.headers()['content-type'],
    });
  });
  page.on('response', (res: Response) => {
    const entry = seen.find((s) => s.url === res.url() && s.method === res.request().method() && s.status === undefined);
    if (entry) entry.status = res.status();
  });
  return seen;
}

/**
 * Signs in under German. The shared `signIn` looks for a button named "Login",
 * which is "Anmelden" here, so this one asks the catalogue.
 */
async function signInGerman(page: Page, creds: { username: string; password: string }): Promise<void> {
  await page.goto('/');
  await waitForFlutterBoot(page);
  await enableFlutterSemantics(page);

  const login = page.getByRole('button', { name: arb.de.login, exact: true });
  await login.waitFor({ state: 'attached', timeout: 60_000 });
  await typeReliably(page.getByRole('textbox', { name: arb.de.username }), creds.username);
  await typeReliably(page.getByLabel(arb.de.password), creds.password);

  const arrived = page
    .getByRole('tablist')
    .or(page.getByRole('button', { name: arb.de.consoleNavDashboard, exact: true }))
    .first();
  for (let attempt = 1; ; attempt++) {
    await login.click();
    try {
      // A refused login (429) hides the button while it is in flight and then
      // shows it again, so "the button went away" is not "signed in".
      await arrived.waitFor({ state: 'attached', timeout: 30_000 });
      return;
    } catch (err) {
      if (attempt === 3) throw err;
      await page.waitForTimeout(62_000);
    }
  }
}

const named = (page: Page, name: string | RegExp) =>
  page.getByRole('button', { name }).first();

/** Reaches "Demo Day" in the Workout Builder, on desktop or on a phone. */
async function openDemoDay(page: Page, builderLabel: string): Promise<void> {
  await navDestination(page, builderLabel).click();
  const day = page
    .getByRole('radio', { name: /Demo Day/ })
    .or(page.getByRole('checkbox', { name: /Demo Day/ }))
    .or(page.getByRole('button', { name: /Demo Day/ }))
    .first();
  await day.waitFor({ state: 'attached', timeout: 30_000 });
  await day.click();
}

async function chooseFile(page: Page, buttonName: string | RegExp, file: string | { name: string; mimeType: string; buffer: Buffer }) {
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.getByRole('button', { name: buttonName }).first().click(),
  ]);
  await chooser.setFiles(file as any);
}

/** Every label the wrap probe saw wrap, and every text it saw cut off, restricted to this feature's. */
async function wrapFindings(page: Page, locale: 'en' | 'de'): Promise<Json[]> {
  await page.waitForFunction(() => typeof (window as any).forgeTextWrapProbe === 'function', null, { timeout: 10_000 });
  const all = JSON.parse(await page.evaluate(() => (window as any).forgeTextWrapProbe())) as Json[];
  const ours = new Set(
    Object.entries(arb[locale])
      .filter(([k, v]) => /^demo/.test(k) && typeof v === 'string' && !v.includes('{'))
      .map(([, v]) => v.trim()),
  );
  // A paragraph is meant to wrap; a label inside a control, or any text cut
  // off, is the defect (docs/text-wrap-check.md).
  return all.filter(
    (f) =>
      ours.has(String(f.text).trim()) &&
      (f.clipped === true || (f.wraps === true && Array.isArray(f.controls) && f.controls.length > 0)),
  );
}

test.describe('trainer demo videos', () => {
  test.skip(!API_ENABLED, 'set E2E_API=1, seed the API, and see e2e/README.md "Demo videos"');

  test('attach, watch, annotate, replace and remove one', async ({ trainerPage: page, request }) => {
    test.setTimeout(240_000);
    const trainerToken = await login(request, TRAINER_CREDENTIALS);
    const { squatId } = await arrange(request, trainerToken);
    const traffic = watchDemoTraffic(page);

    await test.step('the builder offers a demo only where one can be filed', async () => {
      await openDemoDay(page, 'Workout Builder');
      await expect(named(page, 'Add demo video for Back Squat')).toBeVisible({ timeout: 30_000 });
    });

    await test.step('the editor opens empty, with the limits said plainly', async () => {
      await named(page, 'Add demo video for Back Squat').click();
      await expect(page.getByText('No demo yet')).toBeVisible();
      await expect(page.getByText(/MP4 or MOV, up to 30 s and 40\.0 MB/)).toBeVisible();
    });

    await test.step('a broken file is refused before anything is sent', async () => {
      await chooseFile(page, 'Choose video', {
        name: 'broken.mp4',
        mimeType: 'video/mp4',
        buffer: Buffer.from('this is not a video'),
      });
      // The probe gives up after 10 s of silence from the player.
      await expect(page.getByText(/This device can't play that file/)).toBeVisible({ timeout: 30_000 });
      expect(traffic.filter((t) => t.method === 'POST' && t.url.endsWith('/api/exercise-media'))).toHaveLength(0);
    });

    await test.step('a 41 MB file is refused by its size, without a player', async () => {
      await chooseFile(page, 'Choose video', {
        name: 'big.mp4',
        mimeType: 'video/mp4',
        buffer: Buffer.alloc(41 * 1024 * 1024),
      });
      await expect(page.getByText(/This video is 41\.0 MB\. Demos can be up to 40\.0 MB/)).toBeVisible({ timeout: 30_000 });
    });

    await test.step('a 40 second video is refused by its real length', async () => {
      await chooseFile(page, 'Choose video', TOO_LONG);
      await expect(page.getByText('This video is 40 s long. Demos can be up to 30 s.')).toBeVisible({ timeout: 30_000 });
      expect(traffic.filter((t) => t.method === 'POST' && t.url.endsWith('/api/exercise-media'))).toHaveLength(0);
    });

    let firstId = '';
    await test.step('a good one uploads, is confirmed, and plays', async () => {
      await chooseFile(page, 'Choose video', SQUAT);
      await expect(page.getByRole('button', { name: 'Replace' })).toBeVisible({ timeout: 60_000 });

      const mint = traffic.find((t) => t.method === 'POST' && t.url.endsWith('/api/exercise-media'))!;
      const body = JSON.parse(mint.body!);
      firstId = body.id;
      expect(body.exerciseId).toBe(squatId);
      expect(body.contentType).toBe('video/mp4');
      // What the browser's own player reported, not what we hoped: about 3 s.
      expect(body.durationMs).toBeGreaterThan(2500);
      expect(body.durationMs).toBeLessThan(3500);
      expect(body.byteLength).toBeGreaterThan(10_000);
      // 320x180 if the player reported a size; the 16:9 fallback otherwise.
      // Recorded rather than required: see docs/exercise-demo-videos.md §9.
      console.log(`[demo] probe reported ${body.width}x${body.height}, ${body.durationMs} ms`);

      const put = traffic.find((t) => t.method === 'PUT' && /exercise-media(%2F|\/)/i.test(t.url))!;
      expect(put.status).toBe(200);
      const confirm = traffic.find((t) => t.method === 'POST' && t.url.endsWith(`/${firstId}/confirm`))!;
      expect(confirm.status).toBe(200);
    });

    await test.step('the preview is a real <video>: playing, silent, and it loops', async () => {
      const state = await page.waitForFunction(() => {
        const v = document.querySelector('video') as HTMLVideoElement | null;
        if (!v || v.readyState < 2) return null;
        return { muted: v.muted || v.volume === 0, duration: v.duration, w: v.videoWidth, paused: v.paused };
      }, null, { timeout: 30_000 });
      const v = await state.jsonValue();
      expect(v!.muted).toBe(true);
      expect(v!.duration).toBeGreaterThan(2.5);
      expect(v!.w).toBe(320);

      // Looping is watched, not read off an attribute: media_kit's web player
      // implements PlaylistMode.single by reloading the source when playback
      // ends, so `video.loop` is false while it loops. A 3 s clip must reach
      // its end and come back.
      await page.waitForFunction(
        () => {
          const el = document.querySelector('video') as HTMLVideoElement | null;
          if (!el) return false;
          const w = window as any;
          const s = (w.__loopWatch ??= { max: 0, wrapped: false });
          if (el.currentTime > s.max) s.max = el.currentTime;
          if (s.max > 1.5 && el.currentTime < s.max - 1) s.wrapped = true;
          return s.wrapped;
        },
        null,
        { timeout: 30_000, polling: 100 },
      );
      expect(await page.evaluate(() => !(document.querySelector('video') as HTMLVideoElement).paused)).toBe(true);
    });

    await test.step('the real font keeps this feature\'s English labels on one line', async () => {
      expect(await wrapFindings(page, 'en')).toEqual([]);
    });

    await test.step('cues save when the field loses focus', async () => {
      const cues = page.getByRole('textbox', { name: /Coaching cues/ });
      await typeReliably(cues, 'Brace first, then lower slowly.');
      await page.keyboard.press('Tab');
      await expect
        .poll(() => traffic.find((t) => t.method === 'PUT' && t.url.endsWith('/cues'))?.status, { timeout: 15_000 })
        .toBe(200);
    });

    await test.step('the video belongs to the trainer and reaches their client, filed under the exercise', async () => {
      const mine = (await (await request.get(`${API}/api/exercise-media/mine`, { headers: auth(trainerToken) })).json()) as Json[];
      expect(mine.find((m) => m.id === firstId)?.cues).toBe('Brace first, then lower slowly.');

      const robertToken = await login(request, TRAINEE_CREDENTIALS);
      const forMe = (await (await request.get(`${API}/api/exercise-media/for-me`, { headers: auth(robertToken) })).json()) as Json[];
      expect(forMe.find((m) => m.exerciseId === squatId)?.mediaId).toBe(firstId);

      // A byte-range request against the URL a client is handed: what makes it seekable.
      const url = ((await (await request.get(`${API}/api/exercise-media/${firstId}/url`, { headers: auth(robertToken) })).json()) as Json).url;
      const ranged = await request.get(url, { headers: { Range: 'bytes=0-99' } });
      expect(ranged.status()).toBe(206);
      expect((await ranged.body()).length).toBe(100);
    });

    let secondId = '';
    await test.step('replacing keeps the old one until the new one is confirmed, then swaps', async () => {
      await chooseFile(page, 'Replace', SQUAT_AGAIN);
      await expect
        .poll(
          () => traffic.filter((t) => t.method === 'POST' && t.url.endsWith('/confirm')).length,
          { timeout: 60_000 },
        )
        .toBe(2);
      const mint = traffic.filter((t) => t.method === 'POST' && t.url.endsWith('/api/exercise-media')).at(-1)!;
      secondId = JSON.parse(mint.body!).id;
      expect(secondId).not.toBe(firstId);
      // The trainer's cues carry over to the new file.
      expect(JSON.parse(mint.body!).cues).toBe('Brace first, then lower slowly.');

      const old = await request.get(`${API}/api/exercise-media/${firstId}/url`, { headers: auth(trainerToken) });
      expect(old.status()).toBe(404);
      const live = await request.get(`${API}/api/exercise-media/${secondId}/url`, { headers: auth(trainerToken) });
      expect(live.status()).toBe(200);
    });

    await test.step('removing asks first, then really removes', async () => {
      await page.getByRole('button', { name: 'Remove' }).first().click();
      await expect(page.getByText('Remove this demo?')).toBeVisible();
      await page.getByRole('button', { name: 'Cancel' }).click();
      await expect(page.getByRole('button', { name: 'Replace' })).toBeVisible();

      await page.getByRole('button', { name: 'Remove' }).first().click();
      // The dialog's button is the last of two: the editor's own sits underneath it.
      await page.getByRole('button', { name: 'Remove' }).last().click();
      await expect(page.getByText('No demo yet')).toBeVisible({ timeout: 15_000 });

      const gone = await request.get(`${API}/api/exercise-media/${secondId}/url`, { headers: auth(trainerToken) });
      expect(gone.status()).toBe(404);
    });
  });
});

test.describe('trainer demo videos, in German on a 360 px phone', () => {
  test.skip(!API_ENABLED, 'set E2E_API=1, seed the API, and see e2e/README.md "Demo videos"');
  test.use({ locale: 'de-DE', viewport: { width: 360, height: 800 } });

  test('every label of the editor fits, with the real font', async ({ page, request }) => {
    test.setTimeout(240_000);
    const token = await login(request, TRAINER_CREDENTIALS);
    await arrange(request, token);
    await signInGerman(page, TRAINER_CREDENTIALS);

    await openDemoDay(page, arb.de.consoleNavBuilderShort);
    await named(page, 'Demo-Video für Back Squat hinzufügen').click();
    await expect(page.getByText('Noch kein Demo-Video')).toBeVisible();
    expect(await wrapFindings(page, 'de'), 'the empty editor').toEqual([]);

    // The longest message the editor can show.
    await chooseFile(page, 'Video auswählen', {
      name: 'broken.mp4',
      mimeType: 'video/mp4',
      buffer: Buffer.from('this is not a video'),
    });
    await expect(page.getByText(/Maximale Kompatibilität/)).toBeVisible({ timeout: 30_000 });
    expect(await wrapFindings(page, 'de'), 'the longest error').toEqual([]);

    await chooseFile(page, 'Video auswählen', SQUAT);
    await expect(page.getByRole('button', { name: 'Ersetzen' })).toBeVisible({ timeout: 60_000 });
    expect(await wrapFindings(page, 'de'), 'an attached demo').toEqual([]);

    // Clean up through the UI, so a rerun starts from the same place.
    await page.getByRole('button', { name: 'Entfernen' }).first().click();
    await page.getByRole('button', { name: 'Entfernen' }).last().click();
    await expect(page.getByText('Noch kein Demo-Video')).toBeVisible({ timeout: 15_000 });
  });
});

test.describe("a trainee watches their trainer's demo", () => {
  test.skip(!API_ENABLED, 'set E2E_API=1, seed the API, and see e2e/README.md "Demo videos"');
  test.use({ viewport: { width: 390, height: 844 } });

  const CUES = 'Brace first, then lower slowly.';

  /** The trainer attaches SQUAT to the built-in squat, through the API alone. */
  async function attachThroughApi(request: APIRequestContext, trainerToken: string, squatId: string): Promise<string> {
    const headers = auth(trainerToken);
    const id = crypto.randomUUID();
    const bytes = readFileSync(SQUAT);
    const minted = await request.post(`${API}/api/exercise-media`, {
      headers,
      data: {
        id,
        exerciseId: squatId,
        byteLength: bytes.length,
        contentType: 'video/mp4',
        durationMs: 3000,
        width: 320,
        height: 180,
        cues: CUES,
      },
    });
    expect(minted.status(), await minted.text()).toBe(200);
    const put = await request.put(((await minted.json()) as Json).uploadUrl, {
      data: bytes,
      headers: { 'Content-Type': 'video/mp4' },
    });
    expect(put.ok()).toBe(true);
    const confirmed = await request.post(`${API}/api/exercise-media/${id}/confirm`, { headers });
    expect(confirmed.status(), await confirmed.text()).toBe(200);
    return id;
  }

  /** Demo Day, scheduled today in robert's own active plan, so Training lists it. */
  async function scheduleDemoDayToday(request: APIRequestContext, traineeToken: string): Promise<void> {
    const headers = auth(traineeToken);
    const get = async (p: string) => (await request.get(`${API}${p}`, { headers })).json() as Promise<Json[]>;
    const workouts = await get('/api/Workout');
    const day = workouts.find((w) => (w.name ?? w.Name) === 'Demo Day');
    expect(day, 'robert has the "Demo Day" workout the trainer built').toBeTruthy();
    const workoutId = (day!.id ?? day!.Id) as string;

    const today = new Date();
    today.setUTCHours(12, 0, 0, 0);
    const plans = await get('/api/WorkoutPlan');
    const active = plans.find((p) => p.isActive ?? p.IsActive);
    const planId = active ? ((active.id ?? active.Id) as string) : undefined;
    const body = {
      workoutId,
      workoutPlanId: planId,
      scheduledDate: today.toISOString(),
      isCompleted: false,
      isSkipped: false,
    };

    const sessions = await get('/api/ScheduledWorkout');
    const todays = sessions.find(
      (x) =>
        (x.workoutId ?? x.WorkoutId) === workoutId &&
        String(x.scheduledDate ?? x.ScheduledDate).slice(0, 10) === today.toISOString().slice(0, 10),
    );
    const res = todays
      ? await request.put(`${API}/api/ScheduledWorkout/${todays.id ?? todays.Id}`, { headers, data: body })
      : await request.post(`${API}/api/ScheduledWorkout`, { headers, data: body });
    expect(res.status(), await res.text()).toBeLessThan(300);
  }

  test('the icon is in the workout, the sheet plays the video and shows the cues', async ({ page, request }) => {
    test.setTimeout(240_000);
    const trainerToken = await login(request, TRAINER_CREDENTIALS);
    const { squatId } = await arrange(request, trainerToken);
    const mediaId = await attachThroughApi(request, trainerToken, squatId);
    const traineeToken = await login(request, TRAINEE_CREDENTIALS);
    await scheduleDemoDayToday(request, traineeToken);

    // What the browser asks the store for: a seekable video is a 206.
    const blobStatuses: number[] = [];
    page.on('response', (res: Response) => {
      if (res.request().resourceType() === 'media') blobStatuses.push(res.status());
    });

    try {
      await page.goto('/');
      await waitForFlutterBoot(page);
      await enableFlutterSemantics(page);
      await signIn(page, TRAINEE_CREDENTIALS);
      await page
        .waitForResponse((r) => r.url().includes('/api/Sync/changes') && r.ok(), { timeout: 60_000 })
        .catch(() => {});
      await page.waitForTimeout(3_000);

      await test.step('start the day', async () => {
        await navDestination(page, 'Gym').click();
        await page
          .getByRole('group', { name: /Demo Day/ })
          .getByRole('button', { name: 'Start Workout' })
          .click();
      });

      const icon = page.getByRole('button', { name: /^Watch demo for Back Squat/ });
      await test.step('the demo is offered, as an icon in the corner of the exercise card', async () => {
        await expect(icon).toBeVisible({ timeout: 60_000 });
        const box = (await icon.boundingBox())!;
        expect(box.width).toBeGreaterThanOrEqual(44);
        expect(box.height).toBeGreaterThanOrEqual(44);
        // Weight and reps are still above the action panel.
        const next = (await page.getByRole('button', { name: 'Next Set' }).boundingBox())!;
        for (const name of [/^Weight/, /^Reps/]) {
          const field = (await page.getByRole('textbox', { name }).boundingBox())!;
          expect(field.y + field.height, `${name} stays above the panel`).toBeLessThanOrEqual(next.y);
        }
      });

      await test.step('opening it plays the trainer\'s video, and shows their cues', async () => {
        await icon.click();
        await expect(page.getByText('From your coach')).toBeVisible({ timeout: 30_000 });
        await expect(page.getByText(CUES)).toBeVisible();
        // `page.locator` reaches into the platform view's shadow root, which
        // `document.querySelector` does not.
        const video = page.locator('video').first();
        await expect
          .poll(
            () => video.evaluate((v: HTMLVideoElement) => v.readyState >= 2 && v.duration > 2 && v.videoWidth === 320),
            { timeout: 60_000 },
          )
          .toBe(true);
        // Muted: a demo does not speak in a gym unless asked.
        expect(await video.evaluate((v: HTMLVideoElement) => v.muted || v.volume === 0)).toBe(true);
      });

      await test.step('and the store answered with a byte range, so it can be seeked', async () => {
        expect(blobStatuses, 'the video came from the store').not.toHaveLength(0);
        expect(blobStatuses).toContain(206);
      });

      await test.step('a demo the trainer has since removed is gone from the sheet', async () => {
        const gone = await request.delete(`${API}/api/exercise-media/${mediaId}`, { headers: auth(trainerToken) });
        expect(gone.status()).toBe(204);
        // The sheet is dismissed by tapping outside it: Escape does not reach a Flutter web page.
        await page.mouse.click(195, 40);
        // A new address is asked for each time the sheet opens, and the server
        // now answers 404 for it.
        await icon.click();
        await expect(page.getByText('This demo is no longer available.')).toBeVisible({ timeout: 30_000 });
        // The sheet is dismissed by tapping outside it: Escape does not reach a Flutter web page.
        await page.mouse.click(195, 40);
        // The list was read again, so the icon goes away.
        await expect(icon).toHaveCount(0, { timeout: 30_000 });
      });
    } finally {
      for (const m of (await (await request.get(`${API}/api/exercise-media/mine`, { headers: auth(trainerToken) })).json()) as Json[]) {
        if (m.exerciseId === squatId) await request.delete(`${API}/api/exercise-media/${m.id}`, { headers: auth(trainerToken) });
      }
    }
  });
});
