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
  // trainee/food-*.png: the kcal row; one line lower per extra line of the food's name
  kcal1: r(0.03, 0.425, 0.94, 0.048), kcal2: r(0.03, 0.467, 0.94, 0.048), kcal3: r(0.03, 0.509, 0.94, 0.048),
  exKniebeuge: r(0.03, 0.75, 0.94, 0.11), // ex-kniebeuge.png: the library lists "Tiefe Kniebeuge" first; ours is the fourth row
  exWaden: r(0.03, 0.48, 0.94, 0.11), // ex-wadenheben.png: the second row, under the one-legged variant
  exFirst: r(0.03, 0.32, 0.94, 0.14), // trainee/ex-*.png: the exercise the library search found
  planCalendar: r(0, 0.14, 1, 0.5), // trainee/plan.png: the month, today marked
  // client/profile.png
  yourCoach: r(0.04, 0.26, 0.92, 0.09),
  // client/chat-coach.png: the same thread in Sophie's app (1080 x 2280)
  clientChat: r(0.03, 0.48, 0.94, 0.39),
  // client-tom/checkin-form.png: Tom's week, already filled in, and the coach's questions under it
  clientPhotos: r(0, 0.09, 1, 0.44), // client/photos.png: her photo grid in the app
  formWeek: r(0.03, 0.17, 0.94, 0.34), formQuestions: r(0.03, 0.53, 0.94, 0.44),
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
  chat: r(0, 0.44, 1, 0.36), // chat-sophie.png: the thread with Sophie, four messages
  ciQuestions: r(0, 0.13, 1, 0.75), ciKnee: r(0, 0.32, 1, 0.18), // checkin-questions.png: the coach's four questions; the knee one
  ciAnswers: r(0, 0.18, 1, 0.25), // client-sophie-answers.png: her answers to those questions
  rvSessions: r(0, 0.26, 1, 0.07), rvSets: r(0, 0.565, 1, 0.27), // session-review.png: Wed/Fri/Sat sessions; one exercise's sets with RPE
  photos: r(0, 0.17, 1, 0.21), // client-sophie-photos.png: Sophie's three progress photos with dates
  demoEmpty: r(0, 0.61, 1, 0.36), // demo-empty.png: "Noch kein Demo-Video" and Video auswählen
  demoCard: r(0, 0.53, 1, 0.37), demoVideo: r(0, 0.19, 1, 0.76), // demo-button.png: the exercise card with Demo-Video; demo-editor.png: the playing video
  rosterTom: r(0, 0.725, 1, 0.165), // client-sophie-2.png (despite its name, the roster scrolled down): Tom at 35 %
} as const;
