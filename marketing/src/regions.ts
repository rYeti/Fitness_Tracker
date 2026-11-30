import type { Rect } from './types';

// Regions of the captured screens, as fractions of each image, measured on a 10% grid
// overlay of the full-size files in public/marketing/screenshots/ (see screenshots/INVENTORY.md);
// a region guessed from a thumbnail lands a card's height off.
// Recapturing can move them; scripts/render.mjs --stills shows where they land.
// A desktop capture fills a vertical frame at about a third of its width, so a region shown
// whole on a desktop scene is at most ~0.33 wide; a wider one is cut to its middle.
const r = (x: number, y: number, w: number, h: number): Rect => ({ x, y, w, h });

export const R = {
  // console-desktop/client-sophie.png: the weekly check-in, already filled in
  checkinCard: r(0.02, 0.1, 0.96, 0.7),
  checkinStats: r(0.1, 0.25, 0.32, 0.28), // the left column: sessions and days on target
  sessionsTile: r(0.195, 0.28, 0.14, 0.095),
  kcalTile: r(0.665, 0.28, 0.14, 0.095),
  proteinTile: r(0.195, 0.42, 0.14, 0.09),
  weightTile: r(0.665, 0.42, 0.14, 0.09),
  answers: r(0.02, 0.55, 0.3, 0.25),
  // console-desktop/nutrition.png
  ring: r(0.2, 0.13, 0.16, 0.25),
  targets: r(0.19, 0.46, 0.18, 0.2),
  meals: r(0.36, 0.12, 0.4, 0.3),
  templates: r(0.36, 0.46, 0.4, 0.16),
  // console-desktop/dashboard.png
  roster: r(0.3, 0.39, 0.28, 0.31), // second column whole (Markus, Tom), first column half
  sophieTile: r(0.185, 0.4, 0.2, 0.15),
  tomTile: r(0.39, 0.55, 0.2, 0.15),
  adherenceKpi: r(0.4, 0.09, 0.2, 0.13),
  reviewBanner: r(0.18, 0.245, 0.8, 0.06),
  seats: r(0.88, 0.02, 0.11, 0.07),
  // console-desktop/client-tom.png
  tomStats: r(0.02, 0.25, 0.96, 0.27),
  tomSessions: r(0.195, 0.28, 0.14, 0.095),
  tomWaiting: r(0.02, 0.54, 0.3, 0.15),
  tomAdherence: r(0.02, 0.7, 0.32, 0.14),
  // console-desktop/session-review.png
  history: r(0.19, 0.12, 0.23, 0.76),
  setTable: r(0.43, 0.33, 0.4, 0.24),
  sessionDetail: r(0.43, 0.12, 0.55, 0.7),
  // console-desktop/check-ins.png
  checkinList: r(0.18, 0.1, 0.35, 0.5),
  // console-desktop/programmes.png and builder.png
  programmeHeader: r(0.37, 0.08, 0.35, 0.4), // the programme's name and its days
  assignButton: r(0.8, 0.135, 0.17, 0.05),
  builderDays: r(0.18, 0.1, 0.42, 0.5),
  // console-desktop/invite.png
  inviteSheet: r(0.28, 0.64, 0.44, 0.33),
  // trainee/*.png (1080 x 2280 phone captures)
  diarySummary: r(0.04, 0.08, 0.92, 0.25),
  progressTiles: r(0.04, 0.12, 0.92, 0.17),
  progressChart: r(0.04, 0.34, 0.92, 0.38),
  lastTime: r(0.26, 0.365, 0.7, 0.09),
  weightReps: r(0.04, 0.5, 0.92, 0.16),
  nutritionInfo: r(0.04, 0.41, 0.92, 0.25),
  weightChart: r(0.04, 0.07, 0.92, 0.33),
  calendar: r(0.04, 0.14, 0.92, 0.39),
  todayWorkout: r(0.04, 0.54, 0.92, 0.15),
  verifiedList: r(0.04, 0.27, 0.92, 0.5),
  // Crops for the info reels' inline screens (src/info/). Inline, a console crop is drawn at most
  // 890 px wide, so one wider than ~0.3 of the console shrinks its 14 px text below readable.
  inviteCard: r(0.28, 0.66, 0.26, 0.2), // "Kunden einladen", 6 von 30 Kunden
  historyTop: r(0.19, 0.12, 0.23, 0.3), // the first sessions of the history
  setColumns: r(0.43, 0.33, 0.26, 0.24), // set, reps and weight of one exercise
  workoutCard: r(0.04, 0.2, 0.92, 0.47), // from the exercise name to weight and reps
  scannedCard: r(0.04, 0.18, 0.92, 0.5),
  progressCard: r(0.04, 0.11, 0.92, 0.3),
  diaryCard: r(0.04, 0.08, 0.92, 0.28),
  foodNutrients: r(0.03, 0.1, 0.94, 0.4), // trainee/food-*.png: portion and nutrition for that amount
  // trainee/food-*.png: the protein row; it sits lower the more lines the food's name takes
  protein1: r(0.03, 0.48, 0.94, 0.045), protein2: r(0.03, 0.521, 0.94, 0.045), protein3: r(0.03, 0.563, 0.94, 0.045),
  exKniebeuge: r(0.03, 0.75, 0.94, 0.11), // ex-kniebeuge.png: the library lists "Tiefe Kniebeuge" first; ours is the fourth row
  exWaden: r(0.03, 0.48, 0.94, 0.11), // ex-wadenheben.png: the second row, under the one-legged variant
  exFirst: r(0.03, 0.32, 0.94, 0.14), // trainee/ex-*.png: the exercise the library search found
  planCalendar: r(0, 0.14, 1, 0.5), // trainee/plan.png: the month, today marked
  // trainee/diary.png: the day's calories and the three macro columns
  diaryKcal: r(0.04, 0.15, 0.92, 0.065),
  diaryProtein: r(0.04, 0.245, 0.33, 0.13), diaryCarbs: r(0.34, 0.245, 0.32, 0.13), diaryFat: r(0.65, 0.245, 0.31, 0.13),
  // trainee/weight.png: the last two weigh-ins (84,6 and 84,5 kg)
  weightLog: r(0.04, 0.535, 0.92, 0.15),
  // trainee/scanner.png and scanned.png
  scannerCode: r(0.05, 0.46, 0.9, 0.16),
  scannedKcal: r(0.03, 0.465, 0.94, 0.045), scannedProtein: r(0.03, 0.515, 0.94, 0.045), // scanned.png: 96 kcal, 15 g protein
  scannedButton: r(0.03, 0.905, 0.94, 0.075), // "Eintragen · Frühstück"
  // trainee/library.png
  libraryList: r(0.03, 0.33, 0.94, 0.5),
  libraryCreate: r(0.03, 0.255, 0.94, 0.07), // "Eigene Übung erstellen"
  // trainee/workout.png
  workoutHeader: r(0.03, 0.1, 0.94, 0.25), // "Übung 1 von 4", Bankdrücken
  // client/profile.png
  yourCoach: r(0.04, 0.26, 0.92, 0.09),
  // console-mobile/dashboard.png
  mobileKpis: r(0, 0.1, 1, 0.26),
  // console-mobile/client-sophie.png
  mobileCheckin: r(0.03, 0.1, 0.94, 0.45),
} as const;

// console-mobile/*.png: the Trainer Console in its phone layout (1170 x 2532). The info reels show
// these inside a phone, scrolled to the region and outlined, so every app moment reads as the app.
export const M = {
  kpis: r(0, 0.15, 1, 0.18), roster: r(0, 0.47, 1, 0.45), // console-mobile/dashboard.png
  inviteSheet: r(0, 0.66, 1, 0.32), // invite.png: "Kunden einladen", 6 von 30 Kunden, create code
  targets: r(0, 0.68, 1, 0.18), // nutrition.png: training-day and rest-day targets
  ring: r(0, 0.36, 1, 0.24), // nutrition.png: calories against target
  programme: r(0, 0.215, 1, 0.08), // programmes.png: the programme in the library
  sets: r(0, 0.59, 1, 0.22), // session-detail.png: one exercise's sets with reps, weight, RPE
  sessions: r(0, 0.25, 1, 0.07), // session-detail.png: the session history strip
  inbox: r(0, 0.19, 1, 0.47), // check-ins.png: who sent, who is due
  checkinStats: r(0, 0.24, 1, 0.32), // client-sophie.png: 4 von 4, 1.644 / 1.743, 7 von 7, -0,4 kg
  answers: r(0, 0.57, 1, 0.2), // client-sophie.png: energy, sleep, note
  tomWaiting: r(0, 0.53, 1, 0.16), // client-tom.png: waiting for answers, Message Tom
  tomAdherence: r(0, 0.74, 1, 0.14), // client-tom.png: 34 % adherence, last 28 days
  danielTile: r(0, 0.6, 1, 0.15), // dashboard-roster.png: Daniel Krüger, 59 % (amber)
  set1: r(0, 0.665, 1, 0.045), set2: r(0, 0.715, 1, 0.045), set3: r(0, 0.765, 1, 0.045), // session-detail.png: 8/8/7 × 70 kg, RPE 7/8/9
  meals: r(0, 0.3, 1, 0.19), // nutrition-2.png: the meals the client logged
  macros: r(0, 0.56, 1, 0.06), // nutrition.png: protein 133 / 130 g, carbs, fat
  sophieTiles: r(0, 0.32, 1, 0.16), // client-sophie-2.png: 100 %, 65,9 kg, −2,7 kg
  sophiePlan: r(0, 0.495, 1, 0.085), // client-sophie-2.png: her plan, started 6 Oct
  sophieWeight: r(0, 0.6, 1, 0.235), // client-sophie-2.png: weight trend since October
} as const;
