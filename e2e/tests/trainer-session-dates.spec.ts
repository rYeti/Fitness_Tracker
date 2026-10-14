import { test, expect, navDestination, signIn, TRAINER_CREDENTIALS } from '../fixtures/flutter';

/**
 * Session Review dates a session on the day the client trained, not the day
 * before. See docs/trainer-console-session-dates.md.
 *
 * The trainee app stores a session's day as the client's *local midnight*,
 * uploaded as UTC. For a client in Berlin (UTC+2) "27 Sep" arrives as
 * 2026-09-26T22:00:00Z, and the console used to print that instant's UTC date.
 * Every other spec seeds UTC midnights, the one offset at which the bug cannot
 * show, so this one writes the session the way a UTC+2 phone does.
 *
 * It runs with the trainer's browser in three timezones on purpose. The error
 * was the *client's* offset; a fix that called `toLocal()` in the console
 * would look right for a trainer in UTC and break for one west of it.
 *
 * Needs a live API seeded with tools/seed-review-data.mjs, so it is gated like
 * the other signed-in specs. E2E_API_URL is where the probe session is written
 * and read; when it is not the API the bundle was built against
 * (FORGE_API_URL, http://127.0.0.1:5080/ by default) the bundle's requests are
 * redirected to it, so one build can be run against two API versions.
 */
const AUDIT_ENABLED = !!process.env.AUDIT;
const BUNDLE_API = 'http://127.0.0.1:5080';
const API = (process.env.E2E_API_URL ?? BUNDLE_API).replace(/\/$/, '');
const CLIENT_OFFSET_HOURS = 2;
const PROBE = 'Date Probe Upper';

const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
/** What the console's `DateFormat('EEE d MMM', 'en')` prints for a calendar day. */
const label = (d: Date) => `${WEEKDAYS[d.getUTCDay()]} ${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]}`;

async function call(path: string, token: string | null, method = 'GET', body?: unknown) {
  const res = await fetch(`${API}${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 200)}`);
  return text ? JSON.parse(text) : null;
}

/** The day the client trained: three days ago, as a UTC calendar day. */
function trainedDay(): Date {
  const now = new Date();
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() - 3));
}

test.beforeAll(async () => {
  if (!AUDIT_ENABLED) return;
  const login = await call('/api/auth/login', null, 'POST', {
    username: 'robert.meyer',
    password: 'ReviewPass!2026',
  });
  const token = login.token as string;
  // Idempotent: a re-run (or a worker restarted after a failure) must not add a second
  // probe row, or the review lists the same session twice.
  const existing = (await call('/api/Workout', token)) as { id?: string; Id?: string; name?: string; Name?: string }[];
  if (existing.some((w) => (w.name ?? w.Name) === PROBE)) return;
  const workout = await call('/api/Workout', token, 'POST', {
    name: PROBE, description: 'timezone probe', difficulty: 2, estimatedDurationMinutes: 45, isTemplate: false,
  });
  // The instant a UTC+2 phone uploads for "the day": its local midnight in UTC.
  const stored = new Date(trainedDay().getTime() - CLIENT_OFFSET_HOURS * 3_600_000).toISOString();
  await call('/api/ScheduledWorkout', token, 'POST', {
    workoutId: workout.id ?? workout.Id,
    scheduledDate: stored,
    isCompleted: true,
    isSkipped: false,
  });
});

for (const timezoneId of ['UTC', 'America/Los_Angeles', 'Asia/Tokyo']) {
  test.describe(`trainer browser in ${timezoneId}`, () => {
    test.skip(!AUDIT_ENABLED, 'needs a seeded API; set AUDIT=1');
    test.use({ timezoneId });

    test('Session Review lists the session on the day the client trained', async ({ page, appPage: _boot }) => {
      void _boot;
      if (API !== BUNDLE_API) {
        await page.route(`${BUNDLE_API}/**`, async (route) => {
          const url = route.request().url().replace(BUNDLE_API, API);
          await route.continue({ url });
        });
      }
      await signIn(page, TRAINER_CREDENTIALS);

      // On a phone Session Review is behind the bar's More.
      const review = navDestination(page, 'Session Review').or(navDestination(page, 'Review'));
      if (!(await review.count())) await navDestination(page, 'More').click();
      await review.click();
      // `filter({ hasText })` also matches every ancestor that contains the row, so take the
      // last match in document order: the row itself, which is the only node holding
      // both the workout's name and its date.
      const probe = page.locator('flt-semantics').filter({ hasText: PROBE }).last();
      await expect(probe).toBeVisible({ timeout: 60_000 });

      const expected = label(trainedDay());
      const dayBefore = label(new Date(trainedDay().getTime() - 86_400_000));
      const all = await probe.innerText();
      test.info().annotations.push({ type: 'rendered', description: all.replace(/\n+/g, ' | ') });

      await test.info().attach('session-review', { body: await page.screenshot(), contentType: 'image/png' });
      expect(all, `expected ${expected} (client's day), not ${dayBefore}`).toContain(expected);
      expect(all).not.toContain(dayBefore);
    });
  });
}
