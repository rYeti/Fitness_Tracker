import type { NativeDef } from "./native";

// Creator-style scripts. Captions are casual and mostly lower case, the
// way people caption their own posts, with no emoji. The claims are the
// same shipped behaviour as the ad reels (README, "Rules for new reels").
// Every beat shows something sharp: a screenshot, a chat thread or a
// note. A blurred, darkened screen behind a caption reads as a missing
// frame. Tap and rect values are fractions of the screenshot, measured
// on the same grids as reels.ts.

const END_COACH = { en: "the app's called ForgeForm\nfree for 3 clients", de: "die App heißt ForgeForm\nkostenlos für 3 Kunden" };
const END_GYM = { en: "ForgeForm, free on Google Play", de: "ForgeForm, kostenlos bei Google Play" };

export const NATIVE: NativeDef[] = [
  {
    id: "Native-Sunday",
    beats: [
      {
        frames: 55,
        shot: "console/dashboard.webp",
        rect: [0.2, 0, 0.35, 1],
        tap: { x: 0.4, y: 0.31, at: 34 },
        text: { en: "POV: sunday 9pm,\ncheck-in time", de: "POV: Sonntag, 21 Uhr,\nCheck-in-Zeit" },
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
        text: { en: "read the note, mark reviewed", de: "Notiz lesen, als geprüft markieren" },
      },
      { frames: 55, shot: "console/dashboard.webp", rect: [0.2, 0, 0.35, 1], text: END_COACH },
    ],
  },
  {
    id: "Native-AteClean",
    beats: [
      {
        frames: 60,
        chat: {
          name: "Lena Hoffmann",
          messages: [{ text: { en: "Ate clean all week!", de: "Hab die ganze Woche sauber gegessen!" }, time: "19:42", at: 10 }],
        },
        text: { en: "my client:", de: "meine Kundin:" },
      },
      {
        frames: 70,
        shot: "console/nutrition.webp",
        rect: [0.02, 0.19, 0.33, 0.44],
        tap: { x: 0.19, y: 0.4, at: 25 },
        text: { en: "her food diary:", de: "ihr Ernährungstagebuch:" },
      },
      {
        frames: 60,
        shot: "console/nutrition.webp",
        rect: [0.02, 0.6, 0.33, 0.38],
        tap: { x: 0.31, y: 0.74, at: 25 },
        text: { en: "ok… new rest-day target", de: "okay… neues Ruhetags-Ziel" },
      },
      { frames: 50, shot: "console/nutrition.webp", rect: [0.02, 0.19, 0.33, 0.44], text: END_COACH },
    ],
  },
  {
    id: "Native-GreatWeek",
    beats: [
      {
        frames: 55,
        chat: {
          name: "Marco Silva",
          color: "#00838F", // as on the roster
          messages: [{ text: { en: "This week was great!", de: "Woche lief super!" }, time: "18:05", at: 10 }],
        },
        text: { en: "client:", de: "Kunde:" },
      },
      {
        frames: 70,
        shot: "console/dashboard.webp",
        rect: [0.21, 0.6, 0.25, 0.2],
        tap: { x: 0.425, y: 0.725, at: 25 },
        y: 290,
        text: { en: "the roster: 25%", de: "die Kundenliste: 25 %" },
      },
      {
        frames: 75,
        chat: {
          name: "Marco Silva",
          color: "#00838F", // as on the roster
          messages: [
            { text: { en: "This week was great!", de: "Woche lief super!" }, time: "18:05" },
            {
              me: true,
              text: { en: "Glad to hear! Nothing's logged since the 3rd though. All good?", de: "Freut mich! Seit dem 3. ist aber nichts geloggt. Alles okay?" },
              time: "18:07",
              at: 22,
            },
          ],
        },
        text: { en: "message him today,\nnot when he cancels", de: "heute schreiben,\nnicht erst, wenn er kündigt" },
      },
      {
        frames: 50,
        chat: {
          name: "Marco Silva",
          color: "#00838F",
          messages: [
            { text: { en: "This week was great!", de: "Woche lief super!" }, time: "18:05" },
            { me: true, text: { en: "Glad to hear! Nothing's logged since the 3rd though. All good?", de: "Freut mich! Seit dem 3. ist aber nichts geloggt. Alles okay?" }, time: "18:07" },
          ],
        },
        text: END_COACH,
      },
    ],
  },
  {
    id: "Native-StoppedDoing",
    beats: [
      {
        frames: 45,
        shot: "console/checkin.webp",
        card: 1080,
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
        text: { en: "…and her app shows it", de: "…und ihre App zeigt es" },
      },
      { frames: 50, shot: "console/client-app.webp", card: 870, text: END_COACH },
    ],
  },
  {
    id: "Native-NotesApp",
    beats: [
      {
        frames: 70,
        note: {
          title: { en: "Push", de: "Push" },
          lines: [
            { en: "Bench 80x8", de: "Bankdrücken 80x8" },
            { en: "80x8", de: "80x8" },
            { en: "77.5x7", de: "77,5x7" },
            { en: "Incline DB 30x10", de: "Schrägbank KH 30x10" },
            { en: "?", de: "?" },
          ],
        },
        text: { en: "what did i lift last week?", de: "was hatte ich letzte Woche?" },
      },
      {
        frames: 75,
        shot: "phone/workout.png",
        rect: [0, 0.05, 1, 0.84],
        tap: { x: 0.6, y: 0.41, at: 30 },
        text: { en: "or the app just tells you", de: "oder die App sagt's dir" },
      },
      { frames: 50, shot: "phone/workout.png", rect: [0, 0.05, 1, 0.84], text: END_GYM },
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
        text: { en: "scan, check", de: "scannen, prüfen" },
      },
      {
        frames: 50,
        shot: "phone/diary.png",
        rect: [0, 0, 1, 0.84],
        y: 1080,
        text: { en: "logged", de: "geloggt" },
      },
      { frames: 45, shot: "phone/diary.png", rect: [0, 0, 1, 0.84], y: 1080, text: END_GYM },
    ],
  },
];
