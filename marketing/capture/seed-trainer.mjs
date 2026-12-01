#!/usr/bin/env node
/**
 * Seeds a local API with one trainer (Nina Brandt) and six clients whose data
 * differs the way a real roster does: two on track, two slipping, one new,
 * one who stopped logging. Everything goes through the app's own endpoints,
 * exactly like store/screenshots/seed-store.mjs, because the console reads
 * what the API computes from logged rows (adherence, days on target, trends).
 *
 * Local and throwaway: run once against a fresh database (see ../README.md).
 * The trainer's plan is raised to Pro with SQL afterwards, because a Free plan
 * has three seats and the roster needs six; on a real account that is Stripe's job.
 *
 * German by default, because the German market comes first: food, workout and plan
 * names are stored once, in the language they were typed in, so a German console
 * needs German rows. --lang en seeds the English names instead.
 *
 * Usage: node seed-trainer.mjs [--lang de|en] [--api http://127.0.0.1:5080]
 */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

const args = process.argv.slice(2);
const apiFlag = args.indexOf('--api');
const API = (apiFlag >= 0 ? args[apiFlag + 1] : 'http://127.0.0.1:5080').replace(/\/$/, '');
const langFlag = args.indexOf('--lang');
export const LANG = langFlag >= 0 ? args[langFlag + 1] : 'de';
const DE = LANG === 'de';
const CONSENT = '1'; // ConsentVersions.HealthData and .TrainerSharing in the API

export const TRAINER = {
  username: 'nina.coach', password: 'MarketPass!2026', firstName: 'Nina', lastName: 'Brandt',
  email: 'nina.coach@example.com', dateOfBirth: '1988-09-02T00:00:00Z', accountType: 'Trainer',
};

// adherence: share of planned sessions done; logDays: days of the last 14 with meals;
// kcalScale: how close their eating is to the target; weights: start -> now over 8 weeks.
const CLIENTS = [
  { first: 'Sophie', last: 'Keller', sex: 'female', target: 1850, protein: 130, adherence: 1.0, logDays: 14, kcalScale: 0.98, weights: [68.4, 65.9] },
  { first: 'Markus', last: 'Hahn', sex: 'male', target: 2700, protein: 180, adherence: 0.92, logDays: 13, kcalScale: 1.0, weights: [84.0, 86.1] },
  { first: 'Priya', last: 'Nair', sex: 'female', target: 1700, protein: 120, adherence: 0.75, logDays: 11, kcalScale: 1.08, weights: [72.0, 70.6] },
  { first: 'Daniel', last: 'Krüger', sex: 'male', target: 2400, protein: 170, adherence: 0.55, logDays: 8, kcalScale: 1.15, weights: [96.5, 95.8] },
  { first: 'Lena', last: 'Fischer', sex: 'female', target: 2000, protein: 125, adherence: 0.85, logDays: 5, kcalScale: 0.95, weights: [61.0, 61.2], newClient: true },
  { first: 'Tom', last: 'Becker', sex: 'male', target: 2500, protein: 160, adherence: 0.3, logDays: 3, kcalScale: 1.2, weights: [90.2, 90.9] },
];

// [English, German, kcal, protein, carbs, fat] per 100 g (BLS values, as seed-store.mjs uses)
const FOODS_BOTH = {
  oats: ['Rolled oats', 'Haferflocken', 348, 13, 53, 7], skyr: ['Skyr, plain', 'Skyr natur', 64, 10, 3, 1],
  berries: ['Blueberries', 'Heidelbeeren', 61, 1, 10, 1], chicken: ['Chicken breast, pan-fried', 'Hähnchenbrustfilet, gebraten', 145, 31, 0, 2],
  rice: ['White rice, cooked', 'Reis, gekocht', 117, 3, 25, 0], broccoli: ['Broccoli, steamed', 'Brokkoli, gedünstet', 39, 4, 3, 1],
  salmon: ['Salmon fillet', 'Lachsfilet', 180, 20, 0, 11], potato: ['Sweet potato, baked', 'Süßkartoffel, gebacken', 152, 2, 32, 1],
  whey: ['Whey protein, vanilla', 'Whey Protein Vanille', 380, 78, 7, 5], banana: ['Banana', 'Banane', 79, 1, 16, 0],
  almonds: ['Almonds', 'Mandeln', 544, 22, 4, 47],
};
const FOODS = Object.fromEntries(Object.entries(FOODS_BOTH).map(([k, [en, de, ...v]]) => [k, [DE ? de : en, ...v]]));
// [category, [[food, grams per 1000 kcal of target]]] — scaled to each client's target.
const DAY_PLAN = [
  ['Breakfast', [['oats', 30], ['skyr', 110], ['berries', 50]]],
  ['Lunch', [['chicken', 80], ['rice', 120], ['broccoli', 80]]],
  ['Dinner', [['salmon', 65], ['potato', 100], ['broccoli', 60]]],
  ['Snacks', [['whey', 14], ['banana', 55], ['almonds', 8]]],
];
const EXERCISES = [
  ['Bench Press', 'Bankdrücken', '0,4', 60], ['Barbell Row', 'Langhantelrudern', '1,3', 55],
  ['Back Squat', 'Kniebeuge', '5', 80], ['Romanian Deadlift', 'Rumänisches Kreuzheben', '5,1', 70],
  ['Overhead Press', 'Schulterdrücken', '2,4', 35], ['Lat Pulldown', 'Latziehen', '1,3', 50],
];
const WORKOUTS = (DE ? ['Oberkörper A', 'Unterkörper A', 'Oberkörper B', 'Unterkörper B'] : ['Upper A', 'Lower A', 'Upper B', 'Lower B'])
  .map((name, i) => [name, [0xFFFF5722, 0xFF2196F3, 0xFFFF9800, 0xFF4CAF50][i], [[0, 1, 4], [2, 3], [4, 5, 0], [3, 2]][i]]);
const PLAN = DE ? ['Oberkörper / Unterkörper, 4 Tage', 'Vier Einheiten pro Woche'] : ['Upper / Lower, 4 days', 'Four sessions a week'];
const CYCLE = [0, 1, null, 2, 3, null, null]; // Monday-first
const NOTES = DE
  ? ['Fühlte mich stark, letzter Satz ging schnell', 'Unterer Rücken beim RDL etwas fest', 'Schlecht geschlafen, Gewichte gehalten', 'Neue Bestleistung beim Bankdrücken!']
  : ['Felt strong, last set moved fast', 'Lower back tight on the RDLs', 'Slept badly, kept the weights', 'New PR on bench!'];

async function call(path, { method = 'GET', body, token } = {}) {
  const send = () => fetch(`${API}${path}`, {
    method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  let res = await send();
  if (res.status === 429) { console.log(`  rate-limited on ${path}; waiting a minute`); await new Promise((r) => setTimeout(r, 61_000)); res = await send(); }
  const text = await res.text();
  if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 300)}`);
  return text ? JSON.parse(text) : null;
}
const id = (row) => row.id ?? row.Id;
const DAY = 86_400_000;
const now = new Date();
const todayUtc = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
const onDay = (offset) => new Date(todayUtc + offset * DAY + 12 * 3_600_000).toISOString();
const isoDate = (offset) => onDay(offset).slice(0, 10);
const weekday = (offset) => (new Date(todayUtc + offset * DAY).getUTCDay() + 6) % 7; // Monday = 0
// Deterministic "random" so every run seeds the same roster.
const pick = (seed) => { const x = Math.sin(seed * 9301 + 49297) * 233280; return x - Math.floor(x); };

async function register(spec) {
  const { token } = await call('/api/auth/register', { method: 'POST', body: { ...spec, healthConsentVersion: CONSENT } });
  return token;
}

async function seedClient(c, index, trainerToken) {
  const username = `${c.first}.${c.last}`.toLowerCase();
  console.log(`client ${username}`);
  const token = await register({ username, password: TRAINER.password, firstName: c.first, lastName: c.last,
    email: `${username}@example.com`, dateOfBirth: `199${index}-0${index + 1}-1${index}T00:00:00Z` });
  const post = (path, body) => call(path, { method: 'POST', token, body });
  const [w0, w1] = c.weights;
  await call('/api/UserSettings', { method: 'PUT', token, body: { dailyCalorieGoal: c.target, themeMode: 'dark', name: c.first,
    age: 30 + index, heightCm: c.sex === 'male' ? 182 : 168, sex: c.sex, activityLevel: 2, goalType: w1 < w0 ? 0 : 2,
    startingWeight: w0, goalWeight: w1 < w0 ? w0 - 4 : w0 + 3 } });

  const weeks = c.newClient ? 2 : 8;
  for (let ago = weeks * 7; ago >= 0; ago -= 3) {
    const t = 1 - ago / (weeks * 7);
    const wobble = (pick(index * 100 + ago) - 0.5) * 0.6;
    await post('/api/WeightTracking/TrackWeight', { date: onDay(-ago), weight: Math.round((w0 + (w1 - w0) * t + wobble) * 10) / 10 });
  }

  // Meals: logDays of the last 14, most recent first, eaten at kcalScale of the target with daily wobble.
  const foodIds = new Map();
  for (let ago = 0; ago < 14; ago++) {
    if (ago >= c.logDays) break;
    const scale = (c.target / 1000) * c.kcalScale * (0.93 + pick(index * 31 + ago) * 0.14);
    for (const [category, items] of DAY_PLAN) {
      const ids = [];
      for (const [key, per1000] of items) {
        const grams = Math.round(per1000 * scale / 5) * 5;
        const k = `${key}@${grams}`;
        if (!foodIds.has(k)) {
          const [name, ...per100] = FOODS[key];
          const [calories, protein, carbs, fat] = per100.map((v) => Math.round(v * grams / 100));
          foodIds.set(k, id(await post('/api/FoodItem', { name, calories, protein, carbs, fat, gramm: grams })));
        }
        ids.push(foodIds.get(k));
      }
      const meal = await post('/api/Meal', { date: onDay(-ago), category, foodItemId: ids[0] });
      for (const f of ids) await post(`/api/Meal/${id(meal)}/foods/${f}`);
    }
  }

  const exIds = [];
  for (const [name, nameDe, groups] of EXERCISES) {
    exIds.push(id(await post('/api/Exercise/UserExercise', { name, nameDe, description: '', descriptionDe: '', type: 0,
      targetMuscleGroups: groups, imageUrl: '', isCustom: true })));
  }
  const workoutIds = [];
  for (const [name, color, ex] of WORKOUTS) {
    const w = await post('/api/Workout', { name, description: '', difficulty: 2, estimatedDurationMinutes: 55, isTemplate: false, color: color | 0 });
    workoutIds.push(id(w));
    const slots = await post(`/api/Workout/${id(w)}/exercises/batch`, ex.map((e, orderPosition) => ({ exerciseId: exIds[e], orderPosition })));
    for (const s of slots) await post(`/api/Workout/exercises/${id(s)}/sets/batch`, ['6-8', '8-10', '8-10'].map((targetReps, i) => ({ setNumber: i + 1, targetReps, orderPosition: i })));
  }
  const start = -weekday(0) - 7 * (weeks - 1);
  const plan = await post('/api/WorkoutPlan', { name: PLAN[0], description: PLAN[1], startDate: onDay(start),
    cyclePatternJson: JSON.stringify(CYCLE.map((w) => (w === null ? 'Rest Day' : WORKOUTS[w][0]))), isFreeChoice: false,
    durationDays: 7 * (weeks + 4), isActive: true });
  await post(`/api/WorkoutPlan/${id(plan)}/workouts/batch`, workoutIds);
  let done = 0, planned = 0;
  for (let offset = start; offset < start + 7 * (weeks + 1); offset++) {
    const w = CYCLE[weekday(offset)];
    if (w === null) continue;
    const past = offset < 0;
    if (past) planned++;
    const completed = past && pick(index * 7 + offset) < c.adherence;
    const session = await post('/api/ScheduledWorkout', { workoutId: workoutIds[w], workoutPlanId: id(plan), scheduledDate: onDay(offset),
      isCompleted: completed, isSkipped: false });
    if (!completed) continue;
    done++;
    const week = Math.floor((offset - start) / 7);
    const detail = await call(`/api/ScheduledWorkout/${id(session)}`, { token });
    for (const [n, ex] of (detail.exercises ?? []).entries()) {
      const kg = EXERCISES[WORKOUTS[w][2][n]][3] * (c.sex === 'male' ? 1.3 : 0.75) + 2.5 * week;
      const r = Math.round(kg / 2.5) * 2.5;
      await post(`/api/ScheduledWorkout/${id(session)}/exercises/${id(ex)}/sets/batch`, [
        { setNumber: 1, reps: 8, weight: r, weightUnit: 'kg', rpe: 7 }, { setNumber: 2, reps: 8, weight: r, weightUnit: 'kg', rpe: 8 },
        { setNumber: 3, reps: 7, weight: r, weightUnit: 'kg', rpe: 9 }]);
    }
  }
  console.log(`  ${done}/${planned} sessions, ${Math.min(c.logDays, 14)} days of meals`);

  // Join the trainer through the real invite flow.
  const invite = await call('/api/TrainerClient/invite', { method: 'POST', token: trainerToken });
  await post(`/api/TrainerClient/join/${invite.inviteCode ?? invite.InviteCode}`, { version: CONSENT });
  return { token, username };
}

async function main() {
  console.log(`Seeding ${API}`);
  const trainerToken = await register(TRAINER);
  // Six clients need more than the Free plan's three seats (docs/trainer-licensing.md).
  execFileSync('su', ['postgres', '-c', `psql -d forgeform -c "UPDATE \\"TrainerLicences\\" SET \\"Tier\\"=2, \\"SeatLimit\\"=30 WHERE \\"TrainerId\\"=(SELECT \\"Id\\" FROM \\"Users\\" WHERE \\"UserName\\"='${TRAINER.username}')"`], { stdio: 'inherit' });
  const tp = (path, body, method = 'POST') => call(path, { method, token: trainerToken, body });

  const roster = [];
  for (const [i, c] of CLIENTS.entries()) roster.push({ ...c, ...(await seedClient(c, i, trainerToken)) });

  const clients = await call('/api/TrainerConsole/roster', { token: trainerToken }).catch(() => null)
    ?? await call('/api/TrainerClient/clients', { token: trainerToken });
  const list = Array.isArray(clients) ? clients : clients.clients ?? [];
  assert.equal(list.length, CLIENTS.length, 'every client is on the roster');
  const today = weekday(0) + 1; // ISO
  // The coach's own check-in questions beside two built-ins (the check-in question reel); set before anyone answers,
  // since answers are frozen with the questions as asked. A yes/no question is answered "yes" below, so it is one where yes is good.
  await tp('/api/TrainerConsole/check-in-questions', { questions: [
    { kind: 'rating', builtIn: 'energy' },
    { kind: 'rating', text: 'Wie fühlt sich dein Knie an?' },
    { kind: 'yesNo', text: 'Hast du jeden Abend mindestens 7 Stunden geschlafen?' },
    { kind: 'text', builtIn: 'note' },
  ] }, 'PUT');
  for (const c of roster) {
    const row = list.find((r) => JSON.stringify(r).includes(c.first));
    const clientId = row.clientId ?? row.id ?? row.userId;
    await tp(`/api/TrainerConsole/${clientId}/nutrition-targets`, {
      trainingDay: { calories: c.target, proteinG: c.protein, carbsG: Math.round(c.target * 0.45 / 4), fatG: Math.round(c.target * 0.27 / 9) },
      restDay: { calories: c.target - 250, proteinG: c.protein, carbsG: Math.round((c.target - 250) * 0.38 / 4), fatG: Math.round(c.target * 0.3 / 9) },
    }, 'PUT');
    await tp(`/api/TrainerConsole/${clientId}/check-in-settings`, { day: today, macro: 'protein' }, 'PUT');
    if (c.logDays >= 8) { // the engaged clients have answered this week's check-in
      const cur = await call(`/api/CheckIn/current?today=${isoDate(0)}`, { token: c.token });
      const answers = (cur.questions ?? []).map((q, k) => (q.kind === 'text'
        ? { questionId: q.id, text: NOTES[(k + c.first.length) % NOTES.length] }
        : q.kind === 'yesNo' ? { questionId: q.id, yes: true } : { questionId: q.id, rating: 3 + (c.first.length % 3) }));
      await call('/api/CheckIn', { method: 'POST', token: c.token, body: { weekEnding: cur.weekEnding, answers } })
        .then(() => console.log(`  ${c.first} checked in`), (e) => console.log(`  ${c.first} check-in skipped: ${e.message}`));
    }
  }

  // One programme in the library (TrainerProgrammeController), so the library is not empty.
  const ex = async (name) => id(await tp('/api/TrainerConsole/programmes/exercises', { name, description: '', type: 0, targetMuscleGroups: '',
    imageUrl: '', isCustom: true, nameDe: null, descriptionDe: null }));
  const names = DE ? ['Bankdrücken mit Langhantel', 'Brustgestütztes Rudern', 'Kniebeuge', 'Rumänisches Kreuzheben'] : ['Barbell Bench Press', 'Chest-Supported Row', 'Back Squat', 'Romanian Deadlift'];
  const [bench, row, squat, rdl] = [await ex(names[0]), await ex(names[1]), await ex(names[2]), await ex(names[3])];
  await tp('/api/TrainerConsole/programmes', { name: DE ? 'Oberkörper / Unterkörper Kraft' : 'Upper / Lower Strength', description: DE ? '4 Tage · 8 Wochen' : '4 days · 8 weeks', days: [
    { name: WORKOUTS[0][0], difficulty: 1, estimatedDurationMinutes: 70, exercises: [
      { exerciseId: bench, notes: DE ? 'Erste Wiederholung jedes Satzes pausieren' : 'Pause the first rep of each set', targetReps: ['5', '5', '5', '8'] }, { exerciseId: row, targetReps: ['8-10', '8-10', '8-10'] }] },
    { name: WORKOUTS[1][0], difficulty: 1, estimatedDurationMinutes: 65, exercises: [
      { exerciseId: squat, targetReps: ['5', '5', '5'] }, { exerciseId: rdl, targetReps: ['8', '8', '8'] }] }] });
  // Every seeded address counts as confirmed, so the console shows no confirm-your-email banner.
  execFileSync('su', ['postgres', '-c', `psql -d forgeform -c "UPDATE \\"Users\\" SET \\"EmailConfirmedAt\\"=now()"`], { stdio: 'inherit' });
  console.log('Done.');
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
