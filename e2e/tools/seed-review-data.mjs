#!/usr/bin/env node
/**
 * Seeds a running ForgeForm API with one trainee, one trainer, and enough
 * realistic data that every screen renders populated rather than empty.
 *
 * Why the API and not a SQL fixture: the trainee app is local-first. Its
 * screens read a drift/sqlite database on the device, and a fresh browser
 * profile starts that database empty. What fills it is `SyncService.pullAll()`
 * on sign-in — so the only way to get a populated Food or Gym tab in a browser
 * is for the server to have the rows to hand back. Writing them through the
 * app's own endpoints also means this file cannot drift from the schema the
 * way a SQL fixture would.
 *
 * CLAUDE.md asks for placeholder data that looks like real trainer data. The
 * numbers below are plausible rather than round: 2,837 kcal against a 2,900
 * target, 96.1kg on the way from 100 to 95.
 *
 * Usage: node tools/seed-review-data.mjs [--api http://127.0.0.1:5080]
 */

import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';

const args = process.argv.slice(2);
const apiFlag = args.indexOf('--api');
const API = (apiFlag >= 0 ? args[apiFlag + 1] : 'http://127.0.0.1:5080').replace(/\/$/, '');

export const TRAINEE = {
  username: 'robert.meyer',
  password: 'ReviewPass!2026',
  firstName: 'Robert',
  lastName: 'Meyer',
  email: 'robert.meyer@example.com',
  dateOfBirth: '1991-04-12T00:00:00Z',
};

export const TRAINER = {
  username: 'nina.brandt',
  password: 'ReviewPass!2026',
  firstName: 'Nina',
  lastName: 'Brandt',
  email: 'nina.brandt@example.com',
  dateOfBirth: '1988-09-02T00:00:00Z',
  accountType: 'Trainer',
};

/**
 * A third account that is *deliberately never linked to a trainer*.
 *
 * Several screens exist only on one side of `isTrainerClient`: the Profile tab
 * shows "Your coach" when it is true and "Join a trainer" when it is false, and
 * exactly one of those two screens is reachable per account. Linking the main
 * trainee — which is what makes coach chat and the console's Client Detail
 * reachable at all — therefore *removes* the only route to `JoinTrainerScreen`.
 *
 * Keeping an unlinked account in the seed is what stops that from being a
 * trade. Do not link this one to fix a failing test; the failure would be the
 * test asking the wrong account.
 */
export const UNLINKED_TRAINEE = {
  username: 'lena.fischer',
  password: 'ReviewPass!2026',
  firstName: 'Lena',
  lastName: 'Fischer',
  email: 'lena.fischer@example.com',
  dateOfBirth: '1994-11-23T00:00:00Z',
};

// Must match ConsentVersions in the API.
const HEALTH_CONSENT_VERSION = '1';
const TRAINER_SHARING_CONSENT_VERSION = '1';

let quiet = false;
const log = (...a) => { if (!quiet) console.log(...a); };

async function call(path, { method = 'GET', body, token } = {}) {
  const send = () => fetch(`${API}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  let res = await send();
  // Auth allows five requests a minute. A second run against a seeded API
  // spends six (a refused register and a login per account), so the last
  // one waits the window out once rather than failing the run.
  if (res.status === 429 && path.startsWith('/api/auth/')) {
    log(`  rate-limited on ${path}; waiting a minute`);
    await new Promise((r) => setTimeout(r, 61_000));
    res = await send();
  }
  const text = await res.text();
  let parsed;
  try { parsed = text ? JSON.parse(text) : null; } catch { parsed = text; }
  if (!res.ok) {
    throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 300)}`);
  }
  return parsed;
}

/**
 * Register, falling back to login when the account is already there.
 *
 * The API rate-limits auth at 5 requests per window and a 429 presents much
 * like a wrong password, so this is deliberately the only place that touches
 * an auth endpoint more than once per account.
 */
async function account(spec) {
  try {
    // The API refuses an account without the health-data consent (Art. 9 GDPR).
    const created = await call('/api/auth/register', {
      method: 'POST',
      body: { ...spec, healthConsentVersion: HEALTH_CONSENT_VERSION },
    });
    log(`  registered ${spec.username}`);
    return created.token;
  } catch (err) {
    if (!/40[09]|Conflict|exists/i.test(String(err))) throw err;
    const login = await call('/api/auth/login', {
      method: 'POST',
      body: { username: spec.username, password: spec.password },
    });
    log(`  reusing ${spec.username}`);
    // An account seeded before the consent existed would meet the consent screen
    // on sign-in and every test behind the login would stall there.
    await call('/api/auth/health-consent', {
      method: 'POST',
      token: login.token,
      body: { version: HEALTH_CONSENT_VERSION },
    });
    return login.token;
  }
}

const daysAgo = (n) => {
  const d = new Date();
  d.setUTCDate(d.getUTCDate() - n);
  d.setUTCHours(12, 0, 0, 0);
  return d.toISOString();
};

/** Whether `sessions` already hold one of `workoutId` on `isoDate`'s UTC day. */
const scheduledOn = (sessions, workoutId, isoDate) =>
  sessions.some((s) =>
    (s.workoutId ?? s.WorkoutId) === workoutId &&
    String(s.scheduledDate ?? s.ScheduledDate).slice(0, 10) === isoDate.slice(0, 10));

/**
 * A second run against an account that has its data: give today an "Upper A"
 * if it has none, and add nothing else.
 *
 * Every POST below creates a row, so running the whole seed again made a
 * second copy of every food, exercise, workout, plan and session, and the
 * Gym tab listed today's "Upper A" twice. The browser checks then had to
 * pick `.first()` of two identical cards. But the sessions are dated from
 * the day of the run, so a later day still needs today's one.
 */
async function topUpTrainee(token, upperA) {
  const workoutId = upperA.id ?? upperA.Id;
  const sessions = await call('/api/ScheduledWorkout', { token });
  const today = daysAgo(0);
  if (scheduledOn(sessions, workoutId, today)) {
    log('  already seeded; today has its Upper A');
    return;
  }
  const plans = await call('/api/WorkoutPlan', { token });
  const plan = plans.find((p) => (p.name ?? p.Name) === 'Upper / Lower');
  await call('/api/ScheduledWorkout', {
    method: 'POST', token,
    body: {
      workoutId,
      workoutPlanId: plan ? plan.id ?? plan.Id : undefined,
      scheduledDate: today,
      isCompleted: false,
      isSkipped: false,
    },
  });
  log('  already seeded; scheduled today\'s Upper A');
}

/**
 * Body measurements, so Client Detail's card has something to draw. Idempotent
 * on its own, because it runs before the early return below: an API seeded
 * before measurements existed gets them on the next run, once.
 *
 * Every value is optional and the entries differ in which they hold, the way a
 * real log does (a waist most weeks, the hips now and then).
 */
async function seedMeasurements(token) {
  const existing = await call('/api/BodyMeasurement', { token });
  if (existing.length > 0) return;
  const entries = [
    [42, { waistCm: 98.5, hipsCm: 107.0, bodyFatPercent: 27.8 }],
    [28, { waistCm: 96.0 }],
    [14, { waistCm: 94.5, hipsCm: 105.5, chestCm: 108.0 }],
    [2, { waistCm: 92.0, hipsCm: 104.5, bodyFatPercent: 25.9 }],
  ];
  for (const [ago, values] of entries) {
    await call('/api/BodyMeasurement', {
      method: 'POST', token, body: { date: daysAgo(ago), ...values },
    });
  }
  log(`  ${entries.length} body measurements`);
}

/**
 * Progress photos, so the trainee's grid and Client Detail's card have
 * something to draw. Idempotent like the measurements, and quiet about a
 * deployment with no object store: a photo needs one (the e2e API runs with
 * Attachments__Provider=local), and without it the screens show their
 * "not available" state, which is the thing to look at there.
 *
 * Every photo is the fixture's 1x1 JPEG, so a tile is one flat colour; what the
 * seed is for is the count, the dates and the round trip through the store.
 */
async function seedPhotos(token) {
  const listed = await call('/api/ProgressPhoto', { token });
  if (!listed.enabled) { log('  progress photos: no object store here; skipped'); return; }
  if (listed.photos.length > 0) return;
  const jpeg = readFileSync(new URL('../fixtures/test-photo.jpg', import.meta.url));
  const ago = [40, 20, 2];
  for (const days of ago) {
    const id = randomUUID();
    const urls = await call('/api/ProgressPhoto/upload', { method: 'POST', token, body: { photoId: id } });
    for (const url of [urls.uploadUrl, urls.thumbUploadUrl]) {
      const put = await fetch(url, { method: 'PUT', body: jpeg });
      if (!put.ok) throw new Error(`PUT ${url} -> ${put.status}`);
    }
    await call('/api/ProgressPhoto', { method: 'POST', token, body: { id, takenAt: daysAgo(days) } });
  }
  log(`  ${ago.length} progress photos`);
}

async function seedTrainee(token) {
  await seedMeasurements(token);
  await seedPhotos(token);
  const workouts = await call('/api/Workout', { token });
  const upperA = workouts.find((w) => (w.name ?? w.Name) === 'Upper A');
  if (upperA) return topUpTrainee(token, upperA);

  await call('/api/UserSettings', {
    method: 'PUT', token,
    body: {
      dailyCalorieGoal: 2900, themeMode: 'dark', name: 'Robert',
      age: 34, heightCm: 182, sex: 'male',
      activityLevel: 2, goalType: 1,
      startingWeight: 100.0, goalWeight: 95.0,
    },
  });
  log('  settings');

  // A downward trend with a plateau in it, so the chart has a shape rather
  // than a straight line.
  const weights = [
    [42, 100.0], [35, 99.2], [28, 98.4], [21, 98.6],
    [14, 97.5], [7, 96.8], [2, 96.1],
  ];
  for (const [ago, kg] of weights) {
    await call('/api/WeightTracking/TrackWeight', {
      method: 'POST', token, body: { date: daysAgo(ago), weight: kg },
    });
  }
  log(`  ${weights.length} weight records`);

  const foods = [
    ['Greek Yoghurt 0%', 59, 10, 4, 0],
    ['Rolled Oats', 379, 13, 68, 7],
    ['Banana', 89, 1, 23, 0],
    ['Chicken Breast', 165, 31, 0, 4],
    ['Basmati Rice, cooked', 130, 3, 28, 0],
    ['Broccoli, steamed', 35, 2, 7, 0],
    ['Whey Protein Isolate', 373, 82, 6, 3],
    ['Almonds', 579, 21, 22, 50],
    ['Salmon Fillet', 208, 20, 0, 13],
    ['Sweet Potato, baked', 90, 2, 21, 0],
    ['Olive Oil', 884, 0, 0, 100],
    ['Rye Bread', 259, 9, 48, 3],
  ];
  const foodIds = [];
  for (const [name, calories, protein, carbs, fat] of foods) {
    const created = await call('/api/FoodItem', {
      method: 'POST', token,
      body: { name, calories, protein, carbs, fat, gramm: 100 },
    });
    foodIds.push(created.id ?? created.Id);
  }
  log(`  ${foods.length} food items`);

  // One row per user, per day, per category — see
  // docs/trainer-nutrition-duplicate-meals.md. Foods attach to that one row.
  const plan = [
    ['Breakfast', [0, 1, 2]],
    ['Lunch', [3, 4, 5]],
    ['Dinner', [8, 9, 10]],
    ['Snacks', [6, 7]],
  ];
  for (let day = 0; day < 7; day++) {
    for (const [category, indexes] of plan) {
      const meal = await call('/api/Meal', {
        method: 'POST', token,
        body: { date: daysAgo(day), category, foodItemId: foodIds[indexes[0]] },
      });
      const mealId = meal.id ?? meal.Id;
      for (const i of indexes.slice(1)) {
        await call(`/api/Meal/${mealId}/foods/${foodIds[i]}`, { method: 'POST', token });
      }
    }
  }
  log('  7 days of meals');

  // One saved template. Without it `EditMealTemplateScreen` has no route at
  // all: the only way in is the overflow menu on an existing card, so an empty
  // Templates tab makes that screen unreachable rather than empty -- and an
  // unreachable screen is what an audit silently reports as clean.
  await call('/api/MealTemplate', {
    method: 'POST', token,
    body: {
      name: 'Pre-session oats',
      description: 'Oats, banana and whey, 40 minutes before training',
      category: 'Breakfast',
      totalWeightGrams: 320,
      items: [],
    },
  });
  log('  1 meal template');

  // targetMuscleGroups is the app's MuscleGroup indices, comma-separated —
  // chest 0, back 1, shoulders 2, biceps 3, triceps 4, legs 5, abs 6,
  // fullBody 7. Names here once made the app's int.parse throw. And every
  // exercise carries its German name: without one the API stores "", and a
  // German phone showed these workouts with blank exercise names.
  // docs/test-phone-findings-2026-10.md §2.
  const exercises = [
    ['Back Squat', 'Barbell squat to depth', '5',
      'Kniebeuge mit Langhantel', 'Langhantel-Kniebeuge bis in die volle Tiefe'],
    ['Romanian Deadlift', 'Hip hinge, controlled eccentric', '5,1',
      'Rumänisches Kreuzheben', 'Hüftbeuge mit kontrollierter Absenkphase'],
    ['Bench Press', 'Flat barbell press', '0,4',
      'Bankdrücken', 'Langhantel-Drücken auf der Flachbank'],
    ['Pull-Up', 'Full hang to chin over bar', '1,3',
      'Klimmzug', 'Aus dem vollen Hang, bis das Kinn über der Stange ist'],
    ['Overhead Press', 'Standing barbell press', '2,4',
      'Schulterdrücken', 'Langhantel-Drücken im Stehen'],
    ['Barbell Row', 'Bent-over row, braced', '1,3',
      'Langhantelrudern', 'Vorgebeugtes Rudern mit festem Rumpf'],
    ['Leg Press', 'Machine press, full range', '5',
      'Beinpresse', 'An der Maschine, volle Bewegungsweite'],
    ['Walking Lunge', 'Alternating, dumbbells at side', '5',
      'Ausfallschritte im Gehen', 'Im Wechsel, Kurzhanteln seitlich am Körper'],
  ];
  const exerciseIds = [];
  for (const [name, description, targetMuscleGroups, nameDe, descriptionDe] of exercises) {
    const created = await call('/api/Exercise/UserExercise', {
      method: 'POST', token,
      body: {
        name, description, nameDe, descriptionDe, type: 0, targetMuscleGroups,
        imageUrl: '', isCustom: true,
      },
    });
    exerciseIds.push(created.id ?? created.Id);
  }
  log(`  ${exercises.length} exercises`);

  const plannedWorkouts = [
    ['Upper A', 'Horizontal press and pull', [2, 5, 4, 3]],
    ['Lower B', 'Squat focus, posterior chain accessory', [0, 1, 6, 7]],
  ];
  const workoutIds = [];
  for (const [name, description, exerciseIndexes] of plannedWorkouts) {
    const workout = await call('/api/Workout', {
      method: 'POST', token,
      body: { name, description, difficulty: 2, estimatedDurationMinutes: 55, isTemplate: false },
    });
    const workoutId = workout.id ?? workout.Id;
    workoutIds.push(workoutId);
    const workoutExercises = await call(`/api/Workout/${workoutId}/exercises/batch`, {
      method: 'POST', token,
      body: exerciseIndexes.map((exIndex, order) => ({
        exerciseId: exerciseIds[exIndex], orderPosition: order,
      })),
    });

    // Three planned sets per exercise. Without this, ActiveWorkoutView reads
    // `exerciseData.templates[_currentSetIndex]` on an empty list the moment
    // you tap Start Workout, which throws RangeError: Index out of range: no
    // indices are valid: 0 -- a silent crash, since the error handler paints
    // nothing rather than a visible failure. The real app can't produce this:
    // CreateWorkoutView's exercise editor always shows at least one set row,
    // and set templates are added through their own endpoint
    // (`exercises/{id}/sets/batch`) that a workout built through the UI
    // always calls. Seeding exercises without it was building a workout the
    // app itself has no path to.
    for (const we of workoutExercises) {
      const workoutExerciseId = we.id ?? we.Id;
      await call(`/api/Workout/exercises/${workoutExerciseId}/sets/batch`, {
        method: 'POST', token,
        body: [
          { setNumber: 1, targetReps: '8-10', orderPosition: 0 },
          { setNumber: 2, targetReps: '8-10', orderPosition: 1 },
          { setNumber: 3, targetReps: '6-8', orderPosition: 2 },
        ],
      });
    }
  }
  log(`  ${plannedWorkouts.length} workouts, 3 planned sets per exercise`);

  // A plan holding both workouts. Without one, Manage Workouts shows its empty
  // state and the plan editor -- the screen with most of the gym half's
  // buttons -- has nothing to open, so no browser check could ever reach it.
  // The cycle is workout names and "Rest Day", as CreateWorkoutView writes it.
  const workoutPlan = await call('/api/WorkoutPlan', {
    method: 'POST', token,
    body: {
      name: 'Upper / Lower',
      description: 'Four days a week, alternating upper and lower',
      startDate: daysAgo(12),
      cyclePatternJson: JSON.stringify(['Upper A', 'Lower B', 'Rest Day']),
      isFreeChoice: false,
      durationDays: 84,
      isActive: true,
    },
  });
  await call(`/api/WorkoutPlan/${workoutPlan.id ?? workoutPlan.Id}/workouts/batch`, {
    method: 'POST', token, body: workoutIds,
  });
  log('  1 workout plan');

  // Fifteen scheduled sessions with one completed, matching the "1/15" the
  // dashboard stat tile shows.
  let completed = 0;
  for (let i = 0; i < 15; i++) {
    const isCompleted = i === 0;
    if (isCompleted) completed++;
    await call('/api/ScheduledWorkout', {
      method: 'POST', token,
      body: {
        workoutId: workoutIds[i % workoutIds.length],
        // Linked to the plan, as CreateWorkoutView schedules them: with a plan
        // active the Gym tab lists that plan's sessions, and unlinked ones
        // left every day reading "No scheduled workouts".
        workoutPlanId: workoutPlan.id ?? workoutPlan.Id,
        scheduledDate: daysAgo(i - 2),
        isCompleted,
        isSkipped: false,
      },
    });
  }
  log(`  15 scheduled workouts (${completed} completed)`);
}

/**
 * Put the trainee on the trainer's roster, through the real invite flow.
 *
 * Not a direct row insert: a seat is an Active relationship *or* an unexpired
 * Pending invite, and the limit is enforced at mint *and* at redemption
 * (docs/trainer-licensing.md). Minting and redeeming for real is the only way
 * the seeded state is a state the app can actually produce.
 *
 * Without this link the seed had a trainer with an empty roster, which made
 * three screens unreachable rather than merely empty: the console's Client
 * Detail (no client to open), and both halves of coach chat. A previous audit
 * pass recorded the coach chat screen as a possible app defect because its
 * entry point "did not respond within 15s". The entry point was not there.
 */
async function linkTraineeToTrainer(trainerToken, traineeToken) {
  const status = await call('/api/TrainerClient/status', { token: traineeToken });
  if (status?.isTrainerClient) {
    log('  already on the roster');
    return;
  }
  const invite = await call('/api/TrainerClient/invite', { method: 'POST', token: trainerToken });
  const code = invite.inviteCode ?? invite.InviteCode;
  await call(`/api/TrainerClient/join/${code}`, {
    method: 'POST',
    token: traineeToken,
    body: { version: TRAINER_SHARING_CONSENT_VERSION },
  });
  log(`  linked ${TRAINEE.username} to ${TRAINER.username}`);
}

/**
 * One programme in the trainer's library, so the Programmes section, its day
 * editor and the assign sheet render populated rather than as an empty state.
 *
 * Through the programme endpoints, like everything else here. The exercises are
 * the trainer's own, created for the purpose: the system catalogue is the app's
 * to seed, and a seed that depended on it would break on a bare database. A
 * second run adds nothing — a library that already holds a programme is left
 * alone (see the comment on `seedTrainee` for why a rerun must not duplicate).
 */
async function seedProgramme(trainerToken) {
  const existing = await call('/api/TrainerConsole/programmes', { token: trainerToken });
  if (existing.length > 0) {
    log('  programme library already has one');
    return;
  }
  const exercise = async (name) => {
    const created = await call('/api/TrainerConsole/programmes/exercises', {
      method: 'POST',
      token: trainerToken,
      body: {
        name, description: '', type: 0, targetMuscleGroups: '', imageUrl: '',
        isCustom: true, nameDe: null, descriptionDe: null,
      },
    });
    return created.id ?? created.Id;
  };
  const bench = await exercise('Barbell Bench Press');
  const row = await exercise('Chest-Supported Row');
  const squat = await exercise('Back Squat');
  await call('/api/TrainerConsole/programmes', {
    method: 'POST',
    token: trainerToken,
    body: {
      name: 'Upper / Lower Strength',
      description: '4 days · 8 weeks',
      days: [
        {
          name: 'Upper A', difficulty: 1, estimatedDurationMinutes: 70,
          exercises: [
            { exerciseId: bench, notes: 'Pause the first rep of each set', targetReps: ['5', '5', '5', '8'] },
            { exerciseId: row, targetReps: ['8-10', '8-10', '8-10'] },
          ],
        },
        {
          name: 'Lower A', difficulty: 1, estimatedDurationMinutes: 65,
          exercises: [{ exerciseId: squat, targetReps: ['5', '5', '5'] }],
        },
      ],
    },
  });
  log('  1 programme in the trainer\'s library');
}

async function main() {
  quiet = args.includes('--quiet');
  log(`Seeding ${API}`);
  const traineeToken = await account(TRAINEE);
  await seedTrainee(traineeToken);
  const trainerToken = await account(TRAINER);
  await linkTraineeToTrainer(trainerToken, traineeToken);
  await seedProgramme(trainerToken);
  // Registered but given no data and no trainer: this account exists to keep
  // the `!isTrainerClient` arm of the Profile tab reachable. See the comment
  // on UNLINKED_TRAINEE.
  const unlinkedTraineeToken = await account(UNLINKED_TRAINEE);
  log('Done.');
  return { traineeToken, trainerToken, unlinkedTraineeToken };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  main().catch((err) => {
    console.error(String(err));
    process.exit(1);
  });
}

export { main as seed, API };
