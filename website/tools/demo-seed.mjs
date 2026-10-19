#!/usr/bin/env node
/**
 * Seeds an empty local ForgeForm API with the demo coaching week the website's
 * screenshots show: a trainer, Nina Brandt, and five clients, with Lena
 * Hoffmann's week filled in set by set and meal by meal so her check-in
 * arrives complete.
 *
 * Everything goes through the app's own endpoints, like e2e/tools/seed-review-data.mjs,
 * so the data is a state the product can really be in. The people are invented
 * and the caption under the hero screenshot says so.
 *
 * Run against a FRESH database (it does not de-duplicate a second run):
 *   node website/tools/demo-seed.mjs [--api http://127.0.0.1:5080] [--db postgresql://postgres@127.0.0.1:5432/forgeform]
 * A paid plan is something only Stripe grants, so the seed sets the trainer's
 * licence to Solo directly in that local database with psql: five clients do
 * not fit the free plan's three seats, and Pro for clients needs a paid tier.
 * See website/tools/README.md.
 */

import { execFileSync } from 'node:child_process';
import { PASSWORD } from './console.mjs';

const args = process.argv.slice(2);
const apiFlag = args.indexOf('--api');
const API = (apiFlag >= 0 ? args[apiFlag + 1] : 'http://127.0.0.1:5080').replace(/\/$/, '');
const dbFlag = args.indexOf('--db');
const DB = dbFlag >= 0 ? args[dbFlag + 1] : 'postgresql://postgres@127.0.0.1:5432/forgeform';

// Must match ConsentVersions in the API.
const HEALTH_CONSENT_VERSION = '1';
const TRAINER_SHARING_CONSENT_VERSION = '1';

const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function call(path, { method = 'GET', body, token } = {}) {
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(`${API}${path}`, {
      method,
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    // Auth allows five requests a minute; six accounts need one wait.
    if (res.status === 429 && attempt < 8) { await wait(15_000); continue; }
    const text = await res.text();
    if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 300)}`);
    return text ? JSON.parse(text) : null;
  }
}

// The demo clients live in Berlin. The app stores a day as the client's local
// midnight converted to UTC (docs/trainer-console-session-dates.md), so a day
// here is midnight in Berlin. Noon UTC, which looks safer, is exactly where the
// console's nearest-midnight rounding tips over and every day reads a day late.
const ZONE = 'Europe/Berlin';
function offsetMinutes(at) {
  const name = new Intl.DateTimeFormat('en-US', { timeZone: ZONE, timeZoneName: 'longOffset' })
    .formatToParts(at).find((p) => p.type === 'timeZoneName').value; // "GMT+02:00"
  const m = /GMT([+-])(\d{2}):(\d{2})/.exec(name);
  return m ? (m[1] === '-' ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3])) : 0;
}
/** The local calendar day `n` days before today in Berlin, as Y-M-D. */
function berlinDay(n) {
  const today = new Intl.DateTimeFormat('en-CA', { timeZone: ZONE }).format(new Date());
  const d = new Date(`${today}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() - n);
  return d.toISOString().slice(0, 10);
}
/** A day marker: Berlin midnight of the day `n` days ago, as an instant. */
const daysAgo = (n, hour = 0, minute = 0) => {
  const ymd = berlinDay(n);
  const guess = new Date(`${ymd}T${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}:00Z`);
  return new Date(guess.getTime() - offsetMinutes(guess) * 60_000).toISOString();
};

export const TRAINER = { username: 'nina.brandt', firstName: 'Nina', lastName: 'Brandt', accountType: 'Trainer', dateOfBirth: '1988-09-02T00:00:00Z' };
export const CLIENTS = [
  { username: 'lena.hoffmann', firstName: 'Lena', lastName: 'Hoffmann', dateOfBirth: '1994-03-18T00:00:00Z' },
  { username: 'jonas.becker', firstName: 'Jonas', lastName: 'Becker', dateOfBirth: '1990-07-02T00:00:00Z' },
  { username: 'aylin.ozturk', firstName: 'Aylin', lastName: 'Öztürk', dateOfBirth: '1997-12-09T00:00:00Z' },
  { username: 'marco.silva', firstName: 'Marco', lastName: 'Silva', dateOfBirth: '1986-05-27T00:00:00Z' },
  { username: 'priya.kapoor', firstName: 'Priya', lastName: 'Kapoor', dateOfBirth: '1992-10-30T00:00:00Z' },
];

async function register(spec) {
  const created = await call('/api/auth/register', {
    method: 'POST',
    body: {
      ...spec,
      password: PASSWORD,
      email: `${spec.username}@example.com`,
      healthConsentVersion: HEALTH_CONSENT_VERSION,
    },
  });
  return created.token;
}

async function link(trainerToken, clientToken) {
  const invite = await call('/api/TrainerClient/invite', { method: 'POST', token: trainerToken });
  await call(`/api/TrainerClient/join/${invite.inviteCode ?? invite.InviteCode}`, {
    method: 'POST', token: clientToken, body: { version: TRAINER_SHARING_CONSENT_VERSION },
  });
}

// name, description, muscle groups (the app's MuscleGroup indices), German name
const EXERCISES = {
  bench: ['Bench Press', 'Flat barbell press', '0,4', 'Bankdrücken'],
  row: ['Barbell Row', 'Bent-over row, braced', '1,3', 'Langhantelrudern'],
  ohp: ['Overhead Press', 'Standing barbell press', '2,4', 'Schulterdrücken'],
  pulldown: ['Lat Pulldown', 'Wide grip to upper chest', '1,3', 'Latziehen'],
  squat: ['Back Squat', 'High bar, to depth', '5', 'Kniebeuge'],
  rdl: ['Romanian Deadlift', 'Hinge to mid-shin', '5', 'Rumänisches Kreuzheben'],
  lunge: ['Walking Lunge', 'Dumbbells at side', '5', 'Ausfallschritte im Gehen'],
  calf: ['Standing Calf Raise', 'Full stretch at the bottom', '5', 'Wadenheben stehend'],
  incline: ['Incline Dumbbell Press', '30 degree bench', '0,2', 'Schrägbankdrücken mit Kurzhanteln'],
  pullup: ['Pull-Up', 'Full hang to chin over bar', '1,3', 'Klimmzug'],
  cablerow: ['Seated Cable Row', 'Neutral grip, pause at the chest', '1', 'Kabelrudern sitzend'],
  lateral: ['Lateral Raise', 'Dumbbells, slow lower', '2', 'Seitheben'],
  deadlift: ['Deadlift', 'Conventional, from the floor', '1,5', 'Kreuzheben'],
  legpress: ['Leg Press', 'Machine, full range', '5', 'Beinpresse'],
  legcurl: ['Leg Curl', 'Seated machine', '5', 'Beinbeuger'],
  legraise: ['Hanging Leg Raise', 'Slow, no swing', '6', 'Hängendes Beinheben'],
};

// Workout name -> [exercise key, sets of [reps, kg, rpe]]
const DAYS = {
  'Upper A': [
    ['bench', [[8, 80, 7], [8, 80, 7.5], [8, 80, 8], [7, 80, 9]]],
    ['row', [[10, 60, 7], [10, 60, 7], [10, 60, 7.5], [10, 60, 8]]],
    ['ohp', [[8, 40, 7.5], [8, 40, 8], [7, 40, 8.5]]],
    ['pulldown', [[12, 55, 7], [12, 55, 7], [11, 55, 8]]],
  ],
  'Lower A': [
    ['squat', [[6, 100, 7], [6, 100, 7.5], [6, 100, 8], [6, 100, 8.5]]],
    ['rdl', [[8, 80, 7], [8, 80, 7.5], [8, 80, 8]]],
    ['lunge', [[10, 18, 7], [10, 18, 8], [10, 18, 8.5]]],
    ['calf', [[15, 60, 7], [15, 60, 8], [14, 60, 9]]],
  ],
  'Upper B': [
    ['incline', [[10, 28, 7], [10, 28, 7.5], [10, 28, 8], [9, 28, 9]]],
    ['pullup', [[6, 0, 7.5], [6, 0, 8], [6, 0, 8.5], [5, 0, 9]]],
    ['cablerow', [[12, 55, 7], [12, 55, 7.5], [12, 55, 8]]],
    ['lateral', [[15, 8, 7], [15, 8, 8], [14, 8, 9]]],
  ],
  'Lower B': [
    ['deadlift', [[5, 120, 7], [5, 120, 7.5], [5, 120, 8], [5, 120, 8.5]]],
    ['legpress', [[12, 160, 7], [12, 160, 8], [12, 160, 8.5]]],
    ['legcurl', [[12, 40, 7], [12, 40, 8], [11, 40, 9]]],
    ['legraise', [[12, 0, 7], [12, 0, 8], [10, 0, 9]]],
  ],
};

/**
 * Creates the client's exercises, the four days, a plan holding them, and a
 * session for each entry of `schedule` ([daysAgo, workout name, logged]).
 * A logged session gets every set and is completed.
 */
async function seedTraining(token, schedule, { notes = {} } = {}) {
  const exerciseIds = {};
  const keys = new Set(schedule.flatMap(([, day]) => DAYS[day].map(([k]) => k)));
  for (const key of keys) {
    const [name, description, targetMuscleGroups, nameDe] = EXERCISES[key];
    const created = await call('/api/Exercise/UserExercise', {
      method: 'POST', token,
      body: { name, description, nameDe, descriptionDe: null, type: 0, targetMuscleGroups, imageUrl: '', isCustom: true },
    });
    exerciseIds[key] = created.id ?? created.Id;
  }

  const workoutIds = {};
  for (const day of new Set(schedule.map(([, d]) => d))) {
    const workout = await call('/api/Workout', {
      method: 'POST', token,
      body: { name: day, description: null, difficulty: 1, estimatedDurationMinutes: 60, isTemplate: false },
    });
    const workoutId = workout.id ?? workout.Id;
    workoutIds[day] = workoutId;
    const entries = await call(`/api/Workout/${workoutId}/exercises/batch`, {
      method: 'POST', token,
      body: DAYS[day].map(([k], order) => ({ exerciseId: exerciseIds[k], orderPosition: order })),
    });
    for (const [i, we] of entries.entries()) {
      const sets = DAYS[day][i][1];
      await call(`/api/Workout/exercises/${we.id ?? we.Id}/sets/batch`, {
        method: 'POST', token,
        body: sets.map(([reps], n) => ({ setNumber: n + 1, targetReps: String(reps), orderPosition: n })),
      });
    }
  }

  const plan = await call('/api/WorkoutPlan', {
    method: 'POST', token,
    body: {
      name: 'Upper / Lower', description: 'Four days a week',
      startDate: daysAgo(27), cyclePatternJson: JSON.stringify(Object.keys(workoutIds)),
      isFreeChoice: true, durationDays: 84, isActive: true,
    },
  });
  const planId = plan.id ?? plan.Id;
  await call(`/api/WorkoutPlan/${planId}/workouts/batch`, { method: 'POST', token, body: Object.values(workoutIds) });

  for (const [ago, day, logged] of schedule) {
    const session = await call('/api/ScheduledWorkout', {
      method: 'POST', token,
      body: { workoutId: workoutIds[day], workoutPlanId: planId, scheduledDate: daysAgo(ago), isCompleted: false, isSkipped: false },
    });
    if (!logged) continue;
    const sessionId = session.id ?? session.Id;
    const full = await call(`/api/ScheduledWorkout/${sessionId}`, { token });
    const workoutEntries = (await call(`/api/Workout/${workoutIds[day]}`, { token })).exercises;
    // Paired by exercise id, never by position: the lists come back in their own order.
    const keyOfExercise = Object.fromEntries(Object.entries(exerciseIds).map(([k, id]) => [id, k]));
    for (const entry of full.exercises) {
      const weId = entry.workoutExerciseId ?? entry.WorkoutExerciseId;
      const we = workoutEntries.find((w) => (w.id ?? w.Id) === weId);
      const key = keyOfExercise[we.exerciseId ?? we.ExerciseId];
      const [, sets] = DAYS[day].find(([k]) => k === key);
      await call(`/api/ScheduledWorkout/${sessionId}/exercises/${entry.id}/sets/batch`, {
        method: 'POST', token,
        body: sets.map(([reps, weight, rpe], n) => ({
          setNumber: n + 1, reps, weight, weightUnit: 'kg', rpe: Math.round(rpe),
          isCompleted: true,
        })),
      });
      const note = notes[`${ago}:${key}`];
      if (note) await call(`/api/ScheduledWorkout/exercises/${entry.id}/notes`, { method: 'PUT', token, body: { notes: note } });
      await call(`/api/ScheduledWorkout/exercises/${entry.id}/complete`, { method: 'PATCH', token });
    }
    await call(`/api/ScheduledWorkout/${sessionId}/complete`, { method: 'PATCH', token });
  }
}

// One food item per dish, sized as a portion: name, kcal, protein, carbs, fat, grams.
const DISHES = {
  oats: ['Overnight oats with whey', 614, 44, 78, 14, 400],
  skyr: ['Skyr with berries and granola', 401, 32, 48, 9, 300],
  eggs: ['Scrambled eggs on rye', 446, 28, 34, 22, 280],
  bowl: ['Chicken rice bowl', 742, 56, 88, 18, 500],
  wrap: ['Turkey wrap with salad', 598, 44, 60, 20, 360],
  soup: ['Lentil soup with bread', 466, 24, 70, 10, 500],
  yoghurt: ['Greek yoghurt with berries', 212, 20, 24, 4, 250],
  shake: ['Protein shake with milk', 271, 34, 18, 7, 400],
  apple: ['Apple and almonds', 238, 6, 22, 14, 180],
  salmon: ['Salmon, potatoes and greens', 812, 50, 72, 36, 520],
  beef: ['Beef stir-fry with noodles', 756, 48, 90, 22, 500],
  pasta: ['Pasta with tomato and tuna', 702, 40, 100, 16, 500],
};

// daysAgo -> [breakfast, lunch, snack, dinner]
const MENU = {
  6: ['oats', 'bowl', 'yoghurt', 'salmon'],
  5: ['skyr', 'wrap', 'shake', 'beef'],
  4: ['eggs', 'soup', 'apple', 'pasta'],
  3: ['oats', 'bowl', 'shake', 'beef'],
  2: ['skyr', 'soup', 'apple', 'pasta'],
  1: ['oats', 'wrap', 'yoghurt', 'salmon'],
  0: ['eggs', 'bowl', 'shake', 'salmon'],
};

async function seedMeals(token) {
  const ids = {};
  for (const [key, [name, calories, protein, carbs, fat, gramm]] of Object.entries(DISHES)) {
    const created = await call('/api/FoodItem', { method: 'POST', token, body: { name, calories, protein, carbs, fat, gramm } });
    ids[key] = created.id ?? created.Id;
  }
  const categories = ['Breakfast', 'Lunch', 'Snacks', 'Dinner'];
  for (const [ago, dishes] of Object.entries(MENU)) {
    for (const [i, dish] of dishes.entries()) {
      // The create stores the meal row; its foods are attached one by one.
      const meal = await call('/api/Meal', { method: 'POST', token, body: { date: daysAgo(Number(ago)), category: categories[i], foodItemId: ids[dish] } });
      const mealId = meal.id ?? meal.Id;
      const held = (meal.foods ?? meal.foodItems ?? []).map((f) => f.id ?? f.foodItemId);
      if (!held.includes(ids[dish])) await call(`/api/Meal/${mealId}/foods/${ids[dish]}`, { method: 'POST', token });
    }
  }
}

const log = (...a) => console.log(...a);

const trainerToken = await register(TRAINER);
execFileSync('psql', [DB, '-q', '-c', 'update "TrainerLicences" set "Tier" = 1, "SeatLimit" = 10;']);
log('registered', TRAINER.username, 'on Solo');
const tokens = [];
for (const client of CLIENTS) {
  const token = await register(client);
  await link(trainerToken, token);
  tokens.push(token);
  log('registered and linked', client.username);
}
const [lena, jonas, aylin, marco, priya] = tokens;

// Lena: the week the website shows.
await call('/api/UserSettings', {
  method: 'PUT', token: lena,
  body: { dailyCalorieGoal: 2200, themeMode: 'light', name: 'Lena', age: 32, heightCm: 171, sex: 'female', activityLevel: 2, goalType: 0, startingWeight: 80.4, goalWeight: 74.0 },
});
for (const [ago, kg] of [[20, 79.6], [17, 79.3], [13, 79.1], [10, 78.9], [7, 78.8], [6, 78.7], [3, 78.5], [0, 78.2]]) {
  // A weigh-in is a wall-clock time, not a day marker: 07:30 in the morning.
  await call('/api/WeightTracking/TrackWeight', { method: 'POST', token: lena, body: { date: daysAgo(ago, 7, 30), weight: kg } });
}
await seedMeals(lena);
await seedTraining(lena, [
  [13, 'Upper A', true], [12, 'Lower A', true], [10, 'Upper B', true], [8, 'Lower B', true],
  [6, 'Upper A', true], [5, 'Lower A', true], [3, 'Upper B', true], [1, 'Lower B', true],
  [-1, 'Upper A', false], [-2, 'Lower A', false],
], { notes: { '6:bench': 'Left shoulder tight on the last set' } });
log('lena: settings, 8 weigh-ins, 7 days of meals, 8 logged sessions');

// The rest of the roster: enough training that each row has a last session.
await seedTraining(jonas, [[4, 'Upper A', true], [2, 'Lower A', true], [0, 'Upper B', true]]);
await seedTraining(aylin, [[7, 'Upper A', true], [5, 'Lower A', true], [3, 'Upper B', false]]);
await seedTraining(marco, [[13, 'Upper A', true], [8, 'Lower A', false], [5, 'Upper B', false], [1, 'Lower B', false]]);
await seedTraining(priya, [[3, 'Upper A', true], [1, 'Lower A', true], [0, 'Upper B', true]]);
log('roster training');

// One programme in Nina's library, built once to assign to many.
const libraryIds = {};
for (const key of ['bench', 'row', 'ohp', 'pulldown', 'squat', 'rdl', 'lunge', 'calf', 'incline', 'pullup', 'cablerow', 'lateral', 'deadlift', 'legpress', 'legcurl', 'legraise']) {
  const [name, description, targetMuscleGroups, nameDe] = EXERCISES[key];
  const created = await call('/api/TrainerConsole/programmes/exercises', {
    method: 'POST', token: trainerToken,
    body: { name, description, type: 0, targetMuscleGroups, imageUrl: '', isCustom: true, nameDe, descriptionDe: null },
  });
  libraryIds[key] = created.id ?? created.Id;
}
await call('/api/TrainerConsole/programmes', {
  method: 'POST', token: trainerToken,
  body: {
    name: 'Upper / Lower, 4 days', description: 'Hypertrophy block, 8 weeks',
    days: Object.entries(DAYS).map(([name, entries]) => ({
      name, difficulty: 1, estimatedDurationMinutes: 60,
      exercises: entries.map(([key, sets]) => ({ exerciseId: libraryIds[key], targetReps: sets.map(([reps]) => String(reps)) })),
    })),
  },
});
log('programme library');

// Lena's nutrition targets, with a rest day.
const clients = await call('/api/TrainerConsole/roster', { token: trainerToken });
const clientIdFor = (first) => clients.find((c) => c.clientName.startsWith(first)).clientId;
const lenaId = clientIdFor('Lena');
await call(`/api/TrainerConsole/${lenaId}/nutrition-targets`, {
  method: 'PUT', token: trainerToken,
  body: { trainingDay: { calories: 2400, proteinG: 150, carbsG: 270, fatG: 75 }, restDay: { calories: 2100, proteinG: 150, carbsG: 195, fatG: 75 } },
});
log('lena: targets');

// Check-ins: due today for everyone; Lena, Jonas and Priya send theirs, Jonas's is reviewed.
const isoToday = ((new Date(`${berlinDay(0)}T12:00:00Z`).getUTCDay() + 6) % 7) + 1;
const today = berlinDay(0);
const answers = {
  Lena: [lena, 4, 3, 'Left shoulder felt tight on the last bench set. Fine otherwise.'],
  Jonas: [jonas, 5, 4, 'Good week. Squat felt fast again.'],
  Priya: [priya, 3, 2, 'Slept badly after the late shift on Wednesday.'],
};
for (const first of ['Lena', 'Jonas', 'Aylin', 'Marco', 'Priya']) {
  await call(`/api/TrainerConsole/${clientIdFor(first)}/check-in-settings`, {
    method: 'PUT', token: trainerToken, body: { day: isoToday, macro: 'protein' },
  });
}
for (const [first, [token, energy, sleep, note]] of Object.entries(answers)) {
  const current = await call(`/api/CheckIn/current?today=${today}`, { token });
  await call('/api/CheckIn', { method: 'POST', token, body: { weekEnding: current.weekEnding, energy, sleep, note } });
  if (first === 'Lena') log('lena check-in:', JSON.stringify(current.stats));
}
await call(`/api/TrainerConsole/${clientIdFor('Jonas')}/check-ins/${today}/reviewed`, { method: 'POST', token: trainerToken });
log('check-ins: Lena, Jonas (reviewed), Priya sent; Aylin and Marco due');
log('Done.');
