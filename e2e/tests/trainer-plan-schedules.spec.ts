import type { Page } from '@playwright/test';
import { test, expect, navDestination, signIn, typeReliably, TRAINER_CREDENTIALS } from '../fixtures/flutter';

/**
 * Free choice or a Cycle, whenever a plan reaches a client: the assign sheet, a
 * trainer's custom plan, Change schedule, and the running-out badge with its
 * Extend. See docs/trainer-plan-schedules.md.
 *
 * Every assertion about what a client *gets* reads it from the API as the
 * client, not from the console: the console shows what it was told, and a
 * schedule that never reached the server would still render.
 *
 * The first spec to run caught a real defect: the assign sheet's schedule
 * button sat inside the client's CheckboxListTile, which merges its subtree
 * into one checkbox node, so it was not a button to a screen reader -- or to
 * this suite -- until it moved beside the tile.
 *
 * Needs a live API seeded with tools/seed-review-data.mjs and nina.brandt on a
 * paid tier (README), so it is gated like the other signed-in specs. One
 * worker: the tests share one client's plans.
 */
const AUDIT_ENABLED = !!process.env.AUDIT;
const DESKTOP = 'chromium-desktop';
const BUNDLE_API = 'http://127.0.0.1:5080';
const API = (process.env.E2E_API_URL ?? BUNDLE_API).replace(/\/$/, '');
const DAY_MS = 86_400_000;

const EN = {
  programmes: 'Programmes',
  more: 'More',
  assignToClients: 'Assign to clients',
  freeChoice: 'Free choice',
  cycle: 'Cycle',
  apply: 'Apply',
  assign: 'Assign',
  builder: 'Workout Builder',
  login: 'Login',
  username: 'Username',
  password: 'Password',
  changeSchedule: 'Change schedule',
  extend: 'Extend',
  planEndsIn: (n: number) => (n === 0 ? 'Plan ends today' : n === 1 ? 'Plan ends tomorrow' : `Plan ends in ${n} days`),
};
const DE = {
  programmes: 'Programme',
  more: 'Mehr',
  assignToClients: 'Klienten zuweisen',
  freeChoice: 'Freie Auswahl',
  cycle: 'Zyklus',
  apply: 'Übernehmen',
  assign: 'Zuweisen',
  builder: 'Workout Builder',
  login: 'Anmelden',
  username: 'Benutzername',
  password: 'Passwort',
  changeSchedule: 'Zeitplan ändern',
  extend: 'Verlängern',
  planEndsIn: (n: number) => (n === 0 ? 'Plan endet heute' : n === 1 ? 'Plan endet morgen' : `Plan endet in ${n} Tagen`),
};

type Plan = {
  id: string;
  name: string;
  isActive: boolean;
  isFreeChoice: boolean;
  cyclePatternJson: string;
  assignedByTrainer?: boolean;
};
type Session = { scheduledDate: string; workoutPlanId?: string | null; isCompleted: boolean };

async function call<T = unknown>(path: string, token: string | null, method = 'GET', body?: unknown): Promise<T> {
  const res = await fetch(`${API}${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 200)}`);
  return (text ? JSON.parse(text) : null) as T;
}

/**
 * The API allows 5 logins a minute per IP (Program.cs, "auth"), and every test
 * here signs in through the real screen. Each login -- this file's own API ones
 * included -- waits until the last minute holds fewer than 4, so a 429 can
 * never be mistaken for a broken sign-in.
 */
const logins: number[] = [];
async function authGate() {
  for (;;) {
    const now = Date.now();
    while (logins.length && now - logins[0] > 61_000) logins.shift();
    if (logins.length < 4) break;
    await new Promise((r) => setTimeout(r, 61_000 - (now - logins[0]) + 250));
  }
  logins.push(Date.now());
}
const login = async (credentials: { username: string; password: string }) => {
  await authGate();
  return (await call<{ token: string }>('/api/auth/login', null, 'POST', credentials)).token;
};

const utcToday = () => {
  const n = new Date();
  return new Date(Date.UTC(n.getUTCFullYear(), n.getUTCMonth(), n.getUTCDate()));
};
const isoDay = (d: Date | string) => new Date(d).toISOString().slice(0, 10);

let trainer = '';
let client = '';
let clientId = '';
let programmeId = '';
let programmeName = '';
let programmeDays: string[] = [];
let ownPlanId: string | undefined;

const plansOfClient = () => call<Plan[]>('/api/WorkoutPlan', client);
const coachPlans = async () => (await plansOfClient()).filter((p) => p.assignedByTrainer);
const sessionsOf = async (planId: string) =>
  (await call<Session[]>('/api/ScheduledWorkout', client)).filter((s) => s.workoutPlanId === planId);

/** Every plan the trainer gave the client, gone; the client's own plan current again. */
async function reset() {
  for (const p of await coachPlans()) {
    await call(`/api/TrainerConsole/${clientId}/workout-plans/${p.id}`, trainer, 'DELETE');
  }
  if (ownPlanId) await call(`/api/TrainerConsole/${clientId}/workout-plans/${ownPlanId}/activate`, trainer, 'POST');
}

test.beforeAll(async () => {
  if (!AUDIT_ENABLED || test.info().project.name !== DESKTOP) return;
  trainer = await login(TRAINER_LOGIN);
  client = await login(CLIENT_LOGIN);
  clientId = (await call<{ clientId: string }[]>('/api/TrainerConsole/roster', trainer))[0].clientId;
  const programmes = await call<{ id: string; name: string }[]>('/api/TrainerConsole/programmes', trainer);
  programmeId = programmes[0].id;
  programmeName = programmes[0].name;
  const programme = await call<{ days: { id: string }[] }>(`/api/TrainerConsole/programmes/${programmeId}`, trainer);
  programmeDays = programme.days.map((d) => d.id);
  ownPlanId = (await plansOfClient()).find((p) => !p.assignedByTrainer)?.id;
  await reset();
});

test.afterAll(async () => {
  if (AUDIT_ENABLED && test.info().project.name === DESKTOP) await reset();
});

const TRAINER_LOGIN = { username: TRAINER_CREDENTIALS.username, password: TRAINER_CREDENTIALS.password };
const CLIENT_LOGIN = { username: 'robert.meyer', password: 'ReviewPass!2026' };

async function redirectApi(page: Page) {
  await authGate(); // the sign-in that follows
  if (API === BUNDLE_API) return;
  await page.route(`${BUNDLE_API}/**`, (route) => route.continue({ url: route.request().url().replace(BUNDLE_API, API) }));
}

/** The fixture's sign-in names its fields in English; this one takes the locale's. */
async function signInAs(page: Page, labels: typeof EN) {
  const login = page.getByRole('button', { name: labels.login, exact: true });
  await login.waitFor({ state: 'attached', timeout: 60_000 });
  await typeReliably(page.getByRole('textbox', { name: labels.username }), TRAINER_CREDENTIALS.username);
  await typeReliably(page.getByLabel(labels.password), TRAINER_CREDENTIALS.password);
  await login.click();
  await login.waitFor({ state: 'detached', timeout: 60_000 });
  await page
    .getByRole('tablist')
    .or(page.getByRole('button', { name: 'Dashboard', exact: true }))
    .first()
    .waitFor({ state: 'attached', timeout: 60_000 });
}

/** A console destination; on a phone the bar keeps some behind More. */
async function openDestination(page: Page, labels: typeof EN, name: string) {
  const target = navDestination(page, name);
  if (!(await target.count())) await navDestination(page, labels.more).click();
  await navDestination(page, name).click();
}

async function openAssignSheet(page: Page, labels: typeof EN) {
  await openDestination(page, labels, labels.programmes);
  await page.getByRole('button', { name: new RegExp(`^${programmeName}`) }).first().click();
  await page.getByRole('button', { name: labels.assignToClients }).click();
}

/** Plan ends on a day `n` days from now: a 4-week Cycle that began 28 − n − 1 days ago. */
async function assignEndingIn(n: number) {
  const start = new Date(utcToday().getTime() - (28 - n - 1) * DAY_MS);
  return call<Plan>(`/api/TrainerConsole/programmes/${programmeId}/assign`, trainer, 'POST', {
    clientId,
    schedule: { startDate: start.toISOString(), weeks: 4, slots: [programmeDays[0], programmeDays[1], null] },
  });
}

async function planEndsOn(): Promise<string | null> {
  const [entry] = await call<{ planEndsOn: string | null }[]>('/api/TrainerConsole/roster', trainer);
  return entry.planEndsOn;
}

test.describe('plan schedules in the Trainer Console', () => {
  test.describe.configure({ mode: 'serial' });
  test.skip(!AUDIT_ENABLED, 'needs a seeded API; set AUDIT=1');
  // The sidebar's names and the roster's Table view are the desktop layout's.
  test.beforeEach(({}, info) => test.skip(info.project.name !== DESKTOP, 'desktop layout'));

  test('the assign sheet lays a Cycle from the default editor', async ({ page, appPage: _boot }) => {
    void _boot;
    test.setTimeout(240_000);
    await reset();
    await redirectApi(page);
    await signIn(page, TRAINER_CREDENTIALS);

    await openAssignSheet(page, EN);
    // The schedule button is its own control, beside the client's checkbox.
    await page.getByRole('button', { name: EN.freeChoice }).click();
    await page.getByRole('button', { name: EN.cycle, exact: true }).click();
    await page.getByRole('button', { name: EN.apply, exact: true }).click();

    // The row now says what will be sent, and that is the default Cycle:
    // the programme's two days, padded with rest to a week, for 12 weeks.
    await expect(page.getByRole('button', { name: /Cycle · 7 days · 12 wk from/ })).toBeVisible();
    await page.getByRole('button', { name: EN.assign, exact: true }).click();
    // Read from the API: once assigned the row is a disabled checkbox, which
    // merges its "Assigned" badge into one node.
    await expect.poll(async () => (await coachPlans()).length, { timeout: 60_000 }).toBe(1);

    const [plan] = await coachPlans();
    expect(plan.isFreeChoice).toBe(false);
    const pattern = JSON.parse(plan.cyclePatternJson) as (string | null)[];
    expect(pattern).toHaveLength(7);
    expect(pattern.filter(Boolean)).toHaveLength(2);

    // Day 1 and 2 train, the five rest days don't: 12 weeks of two sessions.
    const sessions = (await sessionsOf(plan.id)).map((s) => isoDay(s.scheduledDate)).sort();
    const today = utcToday();
    expect(sessions).toHaveLength(24);
    expect(sessions.slice(0, 2)).toEqual([isoDay(today), isoDay(new Date(today.getTime() + DAY_MS))]);
    expect(sessions).not.toContain(isoDay(new Date(today.getTime() + 2 * DAY_MS)));
  });

  test('Change schedule to Free choice clears what has not been trained, after a confirmation', async ({ page, appPage: _boot }) => {
    void _boot;
    test.setTimeout(240_000);
    await reset();
    const plan = await assignEndingIn(20);
    const all = await sessionsOf(plan.id);
    const isFuture = (s: Session) => new Date(s.scheduledDate) > utcToday();
    const future = all.filter(isFuture);
    const past = all.filter((s) => !isFuture(s));
    expect(future.length).toBeGreaterThan(0);
    expect(past.length).toBeGreaterThan(0);
    await redirectApi(page);
    await signIn(page, TRAINER_CREDENTIALS);

    await openDestination(page, EN, EN.builder);
    await page.getByRole('button', { name: EN.changeSchedule }).click();
    await page.getByRole('button', { name: EN.freeChoice, exact: true }).click();
    await page.getByRole('button', { name: EN.apply, exact: true }).click();

    const confirm = page.getByRole('alertdialog');
    await expect(confirm).toContainText('Change the schedule?');
    // Nothing has been written until it is confirmed.
    expect(await sessionsOf(plan.id)).toHaveLength(all.length);
    await confirm.getByRole('button', { name: EN.changeSchedule }).click();

    await expect
      .poll(async () => (await sessionsOf(plan.id)).filter((s) => new Date(s.scheduledDate) > utcToday()).length, {
        timeout: 30_000,
      })
      .toBe(0);
    // Today and earlier are never touched.
    expect(await sessionsOf(plan.id)).toHaveLength(past.length);
    const [after] = await coachPlans();
    expect(after.isFreeChoice).toBe(true);
  });

  test('a plan that is running out says so everywhere the trainer looks, and Extend fixes it', async ({ page, appPage: _boot }) => {
    void _boot;
    test.setTimeout(240_000);
    await reset();
    await assignEndingIn(2);
    const endsBefore = (await planEndsOn())!;
    const daysLeft = Math.round((new Date(endsBefore).getTime() - utcToday().getTime()) / DAY_MS);
    expect(daysLeft).toBe(2);
    const badge = EN.planEndsIn(daysLeft);
    await redirectApi(page);
    await signIn(page, TRAINER_CREDENTIALS);

    // Roster: Table view, because grid cards are not in the semantics tree.
    await page.getByRole('button', { name: /Table view/i }).first().click({ timeout: 20_000 });
    await expect(page.getByRole('button', { name: new RegExp(`Robert Meyer.*${badge}`) }).first()).toBeVisible();

    // Client Detail.
    await page.getByRole('button', { name: /Robert Meyer/i }).first().click();
    await expect(page.getByText(badge).first()).toBeVisible({ timeout: 30_000 });
    await page.getByRole('button', { name: 'Back' }).click();

    // The builder's banner, and its Extend by the default 4 weeks... pick 12.
    await openDestination(page, EN, EN.builder);
    await expect(page.getByText(badge).first()).toBeVisible({ timeout: 30_000 });
    await page.getByRole('button', { name: EN.extend, exact: true }).click();
    const dialog = page.getByRole('alertdialog');
    await dialog.getByRole('checkbox', { name: '12 wk' }).click();
    await dialog.getByRole('button', { name: EN.extend, exact: true }).click();

    // 12 more weeks, laid by the calendar.
    await expect
      .poll(async () => planEndsOn(), { timeout: 30_000 })
      .toBe(new Date(new Date(endsBefore).getTime() + 84 * DAY_MS).toISOString().replace('.000Z', 'Z'));
    await expect(page.getByText(badge)).toHaveCount(0, { timeout: 30_000 });
  });

  test('a custom plan is a Cycle without a day yet, and asks for one', async ({ page, appPage: _boot }) => {
    void _boot;
    test.setTimeout(240_000);
    await reset();
    await redirectApi(page);
    await signIn(page, TRAINER_CREDENTIALS);

    await openDestination(page, EN, EN.builder);
    await page.getByRole('button', { name: 'New plan' }).click();
    await page.getByRole('button', { name: EN.cycle, exact: true }).click();
    await typeReliably(page.getByRole('textbox', { name: 'Plan name' }), 'Strength block');
    await page.getByRole('button', { name: /^Assign to Robert Meyer/ }).click();

    await expect(page.getByText('Cycle · add days, then set the cycle')).toBeVisible({ timeout: 30_000 });
    const [plan] = await coachPlans();
    expect(plan.isFreeChoice).toBe(false);

    // With no day to pick, Set cycle says what is missing instead of saving rest.
    await page.getByRole('button', { name: 'Set cycle' }).click();
    await page.getByRole('button', { name: EN.apply, exact: true }).click();
    await expect(page.getByText('Pick a workout for at least one day.')).toBeVisible();
    await page.getByRole('button', { name: 'Cancel' }).click();
    expect(await sessionsOf(plan.id)).toHaveLength(0);
  });
});

// The same screens on a 360 px phone in German, where a long label wraps first.
test.describe('plan schedules in German at 360 px', () => {
  test.skip(!AUDIT_ENABLED, 'needs a seeded API; set AUDIT=1');
  // Sets its own 360 px viewport, so one project is enough.
  test.beforeEach(({}, info) => test.skip(info.project.name !== DESKTOP, 'sets its own viewport'));
  test.use({ locale: 'de-DE', viewport: { width: 360, height: 780 } });

  test('no label of the assign sheet, editor, Extend dialog or badge wraps or is cut', async ({ page, appPage: _boot }) => {
    void _boot;
    test.setTimeout(240_000);
    await reset();
    await assignEndingIn(2);
    await redirectApi(page);
    await signInAs(page, DE);

    // A label inside a control that wraps. A paragraph
    // that wraps to three lines is how prose reads on a phone, not a defect.
    type Finding = { text: string; wraps: boolean; clipped: boolean; controls: string[]; width: number; needs: number };
    const findings = async () => {
      await page.waitForFunction(() => typeof (window as any).forgeTextWrapProbe === 'function', null, {
        timeout: 10_000,
      });
      await page.waitForTimeout(500);
      const all = JSON.parse(await page.evaluate(() => (window as any).forgeTextWrapProbe())) as Finding[];
      // Cut-off text is noted, not failed: the programme library behind the
      // sheet ellipsises a day's exercise names on purpose (data of unknown
      // length, docs/text-wrap-check.md).
      for (const f of all.filter((f) => f.clipped)) {
        test.info().annotations.push({ type: 'cut', description: `${f.text} (${f.width}px, needs ${f.needs})` });
      }
      return all
        .filter((f) => f.wraps && f.controls.length > 0)
        .map((f) => `${f.text} (${f.width}px, needs ${f.needs})`);
    };

    // The Cycle editor, from the assign sheet.
    await openAssignSheet(page, DE);
    await page.getByRole('button', { name: DE.freeChoice }).click();
    await page.getByRole('button', { name: DE.cycle, exact: true }).click();
    expect(await findings(), 'schedule editor').toEqual([]);
    await page.getByRole('button', { name: DE.apply, exact: true }).click();
    expect(await findings(), 'assign sheet with a Cycle').toEqual([]);
    await page.keyboard.press('Escape');
    // On a phone the programme is a pushed page, with no nav bar until it is left.
    await page.getByRole('button', { name: /^(Back|Zurück)$/ }).click();

    // The roster's badge, then the builder's banner and Extend dialog.
    // The roster's cards are not in the semantics tree, so the probe is the
    // only witness that the badge is there at all.
    await navDestination(page, 'Start').click();
    await page.waitForFunction(
      (text) => JSON.parse((window as any).forgeRenderedTexts()).some((t: string) => t.includes(text)),
      DE.planEndsIn(2),
      { timeout: 30_000 },
    );
    expect(await findings(), 'roster').toEqual([]);

    await openDestination(page, DE, 'Pläne');
    await expect(page.getByText(DE.planEndsIn(2)).first()).toBeAttached({ timeout: 30_000 });
    expect(await findings(), 'builder banner').toEqual([]);
    await page.getByRole('button', { name: DE.extend, exact: true }).click();
    expect(await findings(), 'extend dialog').toEqual([]);
  });
});
