#!/usr/bin/env node
/**
 * Seeds the two store-screenshot accounts: Alex (English) and Jonas (German).
 *
 * Separate from e2e/tools/seed-review-data.mjs on purpose: that file is the
 * fixture the Playwright suite asserts against, and its counts are load-bearing
 * there. Store artwork wants a fuller account, and one per language, because a
 * food's or a workout's name is stored once, in whatever language it was typed.
 * Exercises are the exception: they carry an English and a German name, and the
 * app shows the one matching its language.
 *
 * Food values are the BLS figures from the app's own verified list
 * (fittnes_tracker/assets/data/verified_foods_de.json), rounded to the API's
 * whole grams; only the whey is a typical label, because BLS has none.
 *
 * Not idempotent: run it once against a fresh database (see README.md).
 *
 * Usage: node seed-store.mjs [--api http://127.0.0.1:5080]
 */
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';

const args = process.argv.slice(2);
const apiFlag = args.indexOf('--api');
const API = (apiFlag >= 0 ? args[apiFlag + 1] : 'http://127.0.0.1:5080').replace(/\/$/, '');
const HEALTH_CONSENT_VERSION = '1'; // must match ConsentVersions in the API

export const ACCOUNTS = {
  en: { username: 'alex.forge', password: 'StorePass!2026', firstName: 'Alex', lastName: 'Carter',
        email: 'alex.forge@example.com', dateOfBirth: '1995-03-18T00:00:00Z' },
  de: { username: 'jonas.forge', password: 'StorePass!2026', firstName: 'Jonas', lastName: 'Weber',
        email: 'jonas.forge@example.com', dateOfBirth: '1995-03-18T00:00:00Z' },
};

// key: [English, German, kcal, protein, carbs, fat] per 100 g
const FOODS = {
  oats: ['Rolled oats', 'Haferflocken', 348, 13, 53, 7],
  skyr: ['Skyr, plain', 'Skyr natur', 64, 10, 3, 1],
  blueberries: ['Blueberries', 'Heidelbeeren', 61, 1, 10, 1],
  banana: ['Banana', 'Banane', 79, 1, 16, 0],
  eggs: ['Eggs', 'Eier', 135, 13, 0, 9],
  ryeBread: ['Wholemeal rye bread', 'Roggenvollkornbrot', 193, 6, 33, 2],
  tomatoes: ['Tomatoes', 'Tomaten', 22, 1, 3, 0],
  quark: ['Low-fat quark', 'Magerquark', 66, 12, 4, 0],
  apple: ['Apple', 'Apfel', 58, 0, 12, 1],
  almonds: ['Almonds', 'Mandeln', 544, 22, 4, 47],
  chicken: ['Chicken breast, pan-fried', 'Hähnchenbrustfilet, gebraten', 145, 31, 0, 2],
  rice: ['White rice, cooked', 'Reis, gekocht', 117, 3, 25, 0],
  broccoli: ['Broccoli, steamed', 'Brokkoli, gedünstet', 39, 4, 3, 1],
  oliveOil: ['Olive oil', 'Olivenöl', 899, 0, 0, 100],
  tuna: ['Tuna in water, drained', 'Thunfisch im eigenen Saft', 95, 23, 0, 0],
  pasta: ['Wholemeal pasta, dry', 'Vollkornnudeln, roh', 356, 14, 63, 3],
  passata: ['Tomato passata', 'Passierte Tomaten', 29, 1, 4, 0],
  salmon: ['Salmon fillet', 'Lachsfilet', 180, 20, 0, 11],
  sweetPotato: ['Sweet potato, baked', 'Süßkartoffel, gebacken', 152, 2, 32, 1],
  greenBeans: ['Green beans, boiled', 'Grüne Bohnen, gekocht', 28, 2, 3, 0],
  turkey: ['Turkey breast, grilled', 'Putenbrust, gegrillt', 139, 32, 0, 1],
  potatoes: ['Potatoes, boiled', 'Kartoffeln, gekocht', 76, 2, 16, 0],
  pepper: ['Red pepper', 'Paprika rot', 36, 1, 6, 0],
  mozzarella: ['Mozzarella light', 'Mozzarella light', 158, 20, 0, 9],
  cottage: ['Cottage cheese', 'Körniger Frischkäse', 73, 12, 3, 1],
  peanutButter: ['Peanut butter', 'Erdnussbutter', 606, 24, 16, 48],
  strawberries: ['Strawberries', 'Erdbeeren', 38, 1, 6, 0],
  whey: ['Whey protein, vanilla', 'Whey Protein Vanille', 380, 78, 7, 5],
  chili: ['Chili con carne', 'Chili con carne', 158, 10, 9, 8],
};

// Each option is [food key, grams eaten]. Rotated so no two days are the same.
const MEALS = {
  Breakfast: [
    [['oats', 70], ['skyr', 250], ['blueberries', 100], ['almonds', 15]],
    [['eggs', 180], ['ryeBread', 100], ['tomatoes', 150]],
    [['quark', 250], ['oats', 50], ['apple', 150], ['almonds', 20]],
  ],
  Lunch: [
    [['chicken', 200], ['rice', 300], ['broccoli', 200], ['oliveOil', 10]],
    [['tuna', 140], ['pasta', 110], ['passata', 200], ['oliveOil', 10]],
    [['turkey', 200], ['potatoes', 400], ['greenBeans', 200]],
  ],
  Dinner: [
    [['salmon', 150], ['sweetPotato', 250], ['greenBeans', 150]],
    [['chili', 400], ['rice', 150]],
    [['eggs', 120], ['mozzarella', 125], ['pepper', 150], ['ryeBread', 80]],
  ],
  Snacks: [
    [['whey', 30], ['banana', 120]],
    [['apple', 150], ['peanutButter', 20]],
    [['cottage', 200], ['strawberries', 150]],
  ],
};

// [English, German, muscle groups, base kg, kg added per week]. Muscle groups
// are the app's MuscleGroup indices: chest 0, back 1, shoulders 2, biceps 3,
// triceps 4, legs 5, abs 6.
const EXERCISES = {
  bench: ['Bench Press', 'Bankdrücken', '0,4', 72.5, 2.5],
  row: ['Barbell Row', 'Langhantelrudern', '1,3', 65, 2.5],
  ohp: ['Overhead Press', 'Schulterdrücken', '2,4', 42.5, 1.25],
  pulldown: ['Lat Pulldown', 'Latziehen', '1,3', 60, 2.5],
  squat: ['Back Squat', 'Kniebeuge', '5', 95, 2.5],
  rdl: ['Romanian Deadlift', 'Rumänisches Kreuzheben', '5,1', 80, 2.5],
  legPress: ['Leg Press', 'Beinpresse', '5', 160, 5],
  calf: ['Standing Calf Raise', 'Wadenheben stehend', '5', 70, 5],
  incline: ['Incline Dumbbell Press', 'Schrägbankdrücken mit Kurzhanteln', '0,2', 26, 2],
  cableRow: ['Seated Cable Row', 'Rudern am Kabelzug', '1,3', 60, 2.5],
  lateral: ['Lateral Raise', 'Seitheben', '2', 10, 1],
  pushdown: ['Triceps Pushdown', 'Trizepsdrücken am Kabel', '4', 30, 2.5],
  deadlift: ['Deadlift', 'Kreuzheben', '5,1', 130, 5],
  split: ['Bulgarian Split Squat', 'Bulgarische Kniebeuge', '5', 20, 2],
  legCurl: ['Lying Leg Curl', 'Beinbeuger liegend', '5', 40, 2.5],
  crunch: ['Cable Crunch', 'Crunch am Kabelzug', '6', 35, 2.5],
};

// [English name, German name, minutes, colour from the plan editor's palette, exercises].
// The calendar dots a completed day only when its workout has a colour. The cycle runs Monday to Sunday.
const WORKOUTS = [
  ['Upper A', 'Oberkörper A', 60, 0xFFFF5722, ['bench', 'row', 'ohp', 'pulldown']],
  ['Lower A', 'Unterkörper A', 55, 0xFF2196F3, ['squat', 'rdl', 'legPress', 'calf']],
  ['Upper B', 'Oberkörper B', 50, 0xFFFF9800, ['incline', 'cableRow', 'lateral', 'pushdown']],
  ['Lower B', 'Unterkörper B', 55, 0xFF4CAF50, ['deadlift', 'split', 'legCurl', 'crunch']],
];
const CYCLE = [0, 1, null, 2, 3, null, null]; // WORKOUTS index per weekday, null = rest
const WEEKS_DONE = 4;   // completed weeks before this one
const WEEKS_AHEAD = 4;  // scheduled weeks from this one on

const TEXT = {
  en: { plan: 'Upper / Lower, 4 days', planDescription: 'Four sessions a week, upper and lower body alternating',
        templates: [['Overnight oats', 'Made the night before, eaten on the way'],
                    ['Post-workout shake', 'Straight after training']] },
  de: { plan: 'Oberkörper / Unterkörper, 4 Tage', planDescription: 'Vier Einheiten pro Woche, Ober- und Unterkörper im Wechsel',
        templates: [['Overnight Oats', 'Am Abend vorbereitet, morgens mitgenommen'],
                    ['Shake nach dem Training', 'Direkt nach dem Training']] },
};

// Weigh-ins: [days ago, kg]. Down 3.4 kg in eight weeks, with the usual wobble.
const WEIGHTS = [[56, 88.0], [52, 87.6], [49, 87.7], [45, 87.1], [42, 86.8], [38, 86.9],
  [35, 86.4], [31, 86.0], [28, 86.1], [24, 85.7], [21, 85.6], [17, 85.2], [14, 85.3],
  [10, 84.9], [7, 84.8], [3, 84.5], [1, 84.6]];

async function call(path, { method = 'GET', body, token } = {}) {
  const send = () => fetch(`${API}${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  let res = await send();
  if (res.status === 429 && path.startsWith('/api/auth/')) { // auth allows five a minute
    console.log(`  rate-limited on ${path}; waiting a minute`);
    await new Promise((r) => setTimeout(r, 61_000));
    res = await send();
  }
  const text = await res.text();
  if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 300)}`);
  return text ? JSON.parse(text) : null;
}

const id = (row) => row.id ?? row.Id;
const DAY = 86_400_000;
const todayUtc = Date.UTC(new Date().getUTCFullYear(), new Date().getUTCMonth(), new Date().getUTCDate());
// Noon UTC is the same calendar day in Europe/Berlin, which the captures use.
const onDay = (offset) => new Date(todayUtc + offset * DAY + 12 * 3_600_000).toISOString();
const weekday = (offset) => (new Date(todayUtc + offset * DAY).getUTCDay() + 6) % 7; // Monday = 0

async function seedAccount(lang) {
  const spec = ACCOUNTS[lang];
  const at = lang === 'en' ? 0 : 1; // index of the name in each table
  console.log(`${lang}: ${spec.username}`);
  const { token } = await call('/api/auth/register', {
    method: 'POST', body: { ...spec, healthConsentVersion: HEALTH_CONSENT_VERSION },
  }).catch((e) => {
    if (/40[09]/.test(String(e))) throw new Error(`${spec.username} exists: recreate the database first (README.md)`);
    throw e;
  });
  const post = (path, body) => call(path, { method: 'POST', token, body });

  await call('/api/UserSettings', {
    method: 'PUT', token,
    body: { dailyCalorieGoal: 2200, themeMode: 'dark', name: spec.firstName, age: 31, heightCm: 181,
            sex: 'male', activityLevel: 2, goalType: 1, startingWeight: 88.0, goalWeight: 82.0 },
  });
  for (const [ago, weight] of WEIGHTS) {
    await post('/api/WeightTracking/TrackWeight', { date: onDay(-ago), weight });
  }
  for (const [ago, values] of [[49, { waistCm: 92.5 }], [28, { waistCm: 90.5, chestCm: 104.0 }], [3, { waistCm: 89.0, chestCm: 104.5 }]]) {
    await post('/api/BodyMeasurement', { date: onDay(-ago), ...values });
  }

  // One food item per portion, as FoodDetailsScreen logs it: gramm is the amount
  // eaten and the values are already scaled to it.
  const foodIds = new Map();
  const food = async (key, grams) => {
    const k = `${key}@${grams}`;
    if (!foodIds.has(k)) {
      const [en, de, ...per100] = FOODS[key];
      const [calories, protein, carbs, fat] = per100.map((v) => Math.round(v * grams / 100));
      foodIds.set(k, id(await post('/api/FoodItem', { name: [en, de][at], calories, protein, carbs, fat, gramm: grams })));
    }
    return foodIds.get(k);
  };
  let dayTotals = [];
  for (let ago = 13; ago >= 0; ago--) {
    let kcal = 0;
    for (const [category, options] of Object.entries(MEALS)) {
      const items = options[(ago + category.length) % options.length];
      const ids = [];
      for (const [key, grams] of items) { ids.push(await food(key, grams)); kcal += FOODS[key][2] * grams / 100; }
      // The meal's own foodItemId is cosmetic; the app lists entries only, so every food is one.
      const meal = await post('/api/Meal', { date: onDay(-ago), category, foodItemId: ids[0] });
      for (const foodId of ids) await post(`/api/Meal/${id(meal)}/foods/${foodId}`);
    }
    dayTotals.push(Math.round(kcal));
  }
  console.log(`  14 days of meals, ${dayTotals.join(' / ')} kcal`);

  for (const [index, [name, description]] of TEXT[lang].templates.entries()) {
    const items = index === 0 ? MEALS.Breakfast[0] : MEALS.Snacks[0];
    const rows = [];
    for (const [key, grams] of items) {
      const [en, de, calories, protein, carbs, fat] = FOODS[key];
      const f = grams / 100;
      rows.push({ foodId: await food(key, grams), foodName: [en, de][at], quantity: grams, unit: 'g',
                  calories: Math.round(calories * f), protein: Math.round(protein * f),
                  carbs: Math.round(carbs * f), fat: Math.round(fat * f) });
    }
    await post('/api/MealTemplate', { name, description, category: index === 0 ? 'Breakfast' : 'Snacks',
      totalWeightGrams: items.reduce((sum, [, g]) => sum + g, 0), items: rows });
  }

  const exerciseIds = {};
  const slotKey = new Map(); // workout exercise id -> EXERCISES key
  for (const [key, [name, nameDe, targetMuscleGroups]] of Object.entries(EXERCISES)) {
    exerciseIds[key] = id(await post('/api/Exercise/UserExercise', {
      name, nameDe, description: '', descriptionDe: '', type: 0, targetMuscleGroups, imageUrl: '', isCustom: true,
    }));
  }
  const keyOf = new Map(Object.entries(exerciseIds).map(([key, exerciseId]) => [exerciseId, key]));
  const workoutIds = [];
  for (const [en, de, minutes, color, keys] of WORKOUTS) {
    // The API's colour is a signed 32-bit int, as WorkoutLimits sends it (toSigned(32)).
    const workout = await post('/api/Workout', { name: [en, de][at], description: '', difficulty: 2,
      estimatedDurationMinutes: minutes, isTemplate: false, color: color | 0 });
    workoutIds.push(id(workout));
    const slots = await post(`/api/Workout/${id(workout)}/exercises/batch`,
      keys.map((key, orderPosition) => ({ exerciseId: exerciseIds[key], orderPosition })));
    for (const slot of slots) {
      slotKey.set(id(slot), keyOf.get(slot.exerciseId ?? slot.ExerciseId));
      await post(`/api/Workout/exercises/${id(slot)}/sets/batch`, ['6-8', '8-10', '8-10']
        .map((targetReps, i) => ({ setNumber: i + 1, targetReps, orderPosition: i })));
    }
  }

  const start = -weekday(0) - 7 * WEEKS_DONE; // Monday, WEEKS_DONE weeks ago
  const plan = await post('/api/WorkoutPlan', {
    name: TEXT[lang].plan, description: TEXT[lang].planDescription, startDate: onDay(start),
    cyclePatternJson: JSON.stringify(CYCLE.map((w) => (w === null ? 'Rest Day' : WORKOUTS[w][at]))),
    isFreeChoice: false, durationDays: 7 * (WEEKS_DONE + WEEKS_AHEAD), isActive: true,
  });
  await post(`/api/WorkoutPlan/${id(plan)}/workouts/batch`, workoutIds);

  let completed = 0, sets = 0;
  for (let offset = start; offset < start + 7 * (WEEKS_DONE + WEEKS_AHEAD); offset++) {
    const w = CYCLE[weekday(offset)];
    if (w === null) continue;
    const done = offset < 0;
    const session = await post('/api/ScheduledWorkout', { workoutId: workoutIds[w], workoutPlanId: id(plan),
      scheduledDate: onDay(offset), isCompleted: done, isSkipped: false });
    if (!done) continue;
    completed++;
    const week = Math.floor((offset - start) / 7); // 0 = oldest; loads climb a step a week
    const detail = await call(`/api/ScheduledWorkout/${id(session)}`, { token });
    for (const ex of detail.exercises ?? []) {
      const [, , , base, step] = EXERCISES[slotKey.get(ex.workoutExerciseId)];
      const kg = base + step * week;
      // The route names it workoutExerciseId, but it takes the scheduled exercise's own id.
      await post(`/api/ScheduledWorkout/${id(session)}/exercises/${id(ex)}/sets/batch`, [
        { setNumber: 1, reps: 8, weight: kg, weightUnit: 'kg', rpe: 7 },
        { setNumber: 2, reps: 8, weight: kg, weightUnit: 'kg', rpe: 8 },
        { setNumber: 3, reps: week === WEEKS_DONE - 1 ? 8 : 7, weight: kg, weightUnit: 'kg', rpe: 9 },
      ]);
      sets += 3;
    }
  }
  console.log(`  ${completed} sessions completed, ${sets} sets logged, today is ${WORKOUTS[CYCLE[weekday(0)]]?.[at] ?? 'a rest day'}`);

  // Self-check: what the screenshots depend on is actually on the server.
  const today = onDay(0).slice(0, 10);
  const meals = await call(`/api/Meal?date=${today}`, { token });
  assert.equal(meals.length, 4, 'four meals logged today');
  const sessions = await call('/api/ScheduledWorkout', { token });
  assert.equal(sessions.filter((s) => s.isCompleted).length, completed, 'completed sessions read back');
  // shortcut: the plan shot needs today to be a training day in CYCLE; on a rest day, capture another day.
  assert.ok(sessions.some((s) => String(s.scheduledDate).slice(0, 10) === today), 'a session is scheduled today');
}

// Seed only when run, so capture.mjs can import ACCOUNTS.
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  for (const lang of Object.keys(ACCOUNTS)) await seedAccount(lang);
  console.log('Done.');
}
