import type { NativeDef } from "./native";

// Creator-style scripts. Captions are casual and mostly lower case, the
// way people caption their own posts; the claims are the same shipped
// behaviour as the ad reels (README, "Rules for new reels").
// Tap and rect values are fractions of the screenshot, measured on the
// same grids as reels.ts.

const END_COACH = { en: "the app's called ForgeForm\nfree for 3 clients", de: "die App heißt ForgeForm\nkostenlos für 3 Kunden" };
const END_GYM = { en: "ForgeForm · free on Google Play", de: "ForgeForm · kostenlos bei Google Play" };

export const NATIVE: NativeDef[] = [
  {
    id: "Native-Sunday",
    beats: [
      {
        frames: 50,
        shot: "console/dashboard.webp",
        rect: [0.2, 0, 0.35, 1],
        blur: true,
        y: 720,
        text: { en: "POV: sunday 9pm\nand 14 check-ins\nare still open 😮‍💨", de: "POV: Sonntag, 21 Uhr\nund 14 Check-ins\nsind noch offen 😮‍💨" },
      },
      {
        frames: 75,
        shot: "console/checkin.webp",
        card: 1080,
        tap: { x: 0.5, y: 0.47, at: 30 },
        text: { en: "except now the numbers\nfill themselves in", de: "nur füllen sich die Zahlen\njetzt selbst aus" },
      },
      {
        frames: 60,
        shot: "console/checkin.webp",
        rect: [0.03, 0.62, 0.62, 0.36],
        card: 900,
        tap: { x: 0.155, y: 0.93, at: 28 },
        text: { en: "read the note → reviewed ✅", de: "Notiz lesen → erledigt ✅" },
      },
      { frames: 55, shot: "console/dashboard.webp", rect: [0.2, 0, 0.35, 1], text: END_COACH },
    ],
  },
  {
    id: "Native-AteClean",
    beats: [
      {
        frames: 55,
        shot: "console/chat.webp",
        blur: true,
        text: { en: "my client: “ate clean\nall week 🙏”", de: "meine Kundin: „hab die ganze\nWoche sauber gegessen 🙏“" },
      },
      {
        frames: 70,
        shot: "console/nutrition.webp",
        rect: [0.02, 0.19, 0.33, 0.44],
        tap: { x: 0.19, y: 0.4, at: 25 },
        text: { en: "their food diary: 👀", de: "ihr Ernährungstagebuch: 👀" },
      },
      {
        frames: 60,
        shot: "console/nutrition.webp",
        rect: [0.02, 0.6, 0.33, 0.38],
        tap: { x: 0.31, y: 0.74, at: 25 },
        text: { en: "ok… new rest-day target 😅", de: "okay… neues Ruhetags-Ziel 😅" },
      },
      { frames: 50, shot: "console/nutrition.webp", rect: [0.02, 0.19, 0.33, 0.44], blur: true, y: 760, text: END_COACH },
    ],
  },
  {
    id: "Native-GreatWeek",
    beats: [
      {
        frames: 50,
        shot: "console/dashboard.webp",
        rect: [0.21, 0.6, 0.25, 0.2],
        blur: true,
        y: 720,
        text: { en: "client: “this week\nwas great 💪”", de: "Kunde: „Woche lief\nsuper 💪“" },
      },
      {
        frames: 70,
        shot: "console/dashboard.webp",
        rect: [0.21, 0.6, 0.25, 0.2],
        tap: { x: 0.425, y: 0.725, at: 25 },
        text: { en: "the roster: 25% 💀", de: "die Kundenliste: 25 % 💀" },
      },
      {
        frames: 60,
        shot: "console/chat.webp",
        blur: true,
        text: { en: "message him today,\nnot when he cancels", de: "heute schreiben,\nnicht erst wenn er kündigt" },
      },
      { frames: 50, shot: "console/dashboard.webp", rect: [0.21, 0.6, 0.25, 0.2], blur: true, y: 760, text: END_COACH },
    ],
  },
  {
    id: "Native-StoppedDoing",
    beats: [
      {
        frames: 45,
        shot: "console/checkin.webp",
        card: 1080,
        blur: true,
        y: 720,
        text: { en: "things i stopped doing\nas an online coach:", de: "Dinge, die ich als\nOnline-Coach nicht\nmehr mache:" },
      },
      {
        frames: 55,
        shot: "console/programmes.webp",
        rect: [0.4, 0.1, 0.58, 0.5],
        card: 800,
        tap: { x: 0.85, y: 0.27, at: 28 },
        text: { en: "1. writing the same plan\nfor every client", de: "1. denselben Plan für\njeden Kunden schreiben" },
      },
      {
        frames: 55,
        shot: "console/checkin.webp",
        card: 1080,
        text: { en: "2. chasing check-ins\nin WhatsApp", de: "2. Check-ins per WhatsApp\nhinterherlaufen" },
      },
      {
        frames: 55,
        shot: "console/session-review.webp",
        rect: [0.36, 0.5, 0.61, 0.46],
        card: 1000,
        text: { en: "3. asking “did you\nactually train?”", de: "3. fragen: „hast du\nwirklich trainiert?“" },
      },
      {
        frames: 55,
        shot: "console/nutrition.webp",
        rect: [0.02, 0.19, 0.33, 0.44],
        text: { en: "4. guessing their macros", de: "4. Makros raten" },
      },
      {
        frames: 55,
        shot: "console/dashboard.webp",
        rect: [0.2, 0, 0.35, 1],
        text: { en: "all in one app: ForgeForm\nfree for 3 clients", de: "alles in einer App: ForgeForm\nkostenlos für 3 Kunden" },
      },
    ],
  },
  {
    id: "Native-BothScreens",
    beats: [
      {
        frames: 60,
        shot: "phone/workout.png",
        rect: [0, 0.05, 1, 0.84],
        tap: { x: 0.5, y: 0.87, at: 32 },
        text: { en: "my client logs a set…", de: "meine Kundin loggt einen Satz…" },
      },
      {
        frames: 60,
        shot: "console/session-review.webp",
        rect: [0.36, 0.5, 0.61, 0.46],
        card: 1000,
        text: { en: "…and it's on my screen", de: "…und er ist bei mir" },
      },
      {
        frames: 60,
        shot: "console/nutrition.webp",
        rect: [0.02, 0.6, 0.33, 0.38],
        tap: { x: 0.31, y: 0.74, at: 28 },
        text: { en: "i change her target…", de: "ich ändere ihr Ziel…" },
      },
      {
        frames: 60,
        shot: "console/client-app.webp",
        card: 870,
        text: { en: "…her app shows it 👌", de: "…ihre App zeigt es 👌" },
      },
      { frames: 50, shot: "console/client-app.webp", card: 870, blur: true, y: 760, text: END_COACH },
    ],
  },
  {
    id: "Native-NotesApp",
    beats: [
      {
        frames: 70,
        y: 560,
        text: {
          en: "bench 80x8\n80x8\n77.5x7??\nwhat did i lift last week 🤔",
          de: "Bank 80x8\n80x8\n77,5x7??\nwas hatte ich letzte Woche 🤔",
        },
      },
      {
        frames: 75,
        shot: "phone/workout.png",
        rect: [0, 0.05, 1, 0.84],
        tap: { x: 0.6, y: 0.41, at: 30 },
        text: { en: "or the app just tells you 👇", de: "oder die App sagt's dir 👇" },
      },
      { frames: 50, shot: "phone/workout.png", rect: [0, 0.05, 1, 0.84], blur: true, y: 760, text: END_GYM },
    ],
  },
  {
    id: "Native-Scan",
    beats: [
      {
        frames: 50,
        shot: "phone/scanner.png",
        rect: [0, 0.08, 1, 0.84],
        tap: { x: 0.5, y: 0.53, at: 26 },
        y: 1080,
        text: { en: "how i log food now:", de: "so logge ich jetzt Essen:" },
      },
      {
        frames: 50,
        shot: "phone/scanned.png",
        rect: [0, 0.12, 1, 0.84],
        tap: { x: 0.5, y: 0.945, at: 28 },
        y: 1080,
        text: { en: "scan → check ✅", de: "scannen → prüfen ✅" },
      },
      {
        frames: 50,
        shot: "phone/diary.png",
        rect: [0, 0, 1, 0.84],
        y: 1080,
        text: { en: "→ logged ✅", de: "→ geloggt ✅" },
      },
      { frames: 45, shot: "phone/diary.png", rect: [0, 0, 1, 0.84], blur: true, y: 760, text: END_GYM },
    ],
  },
];
