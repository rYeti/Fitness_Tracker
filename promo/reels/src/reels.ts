import type { CtaProps, ShotProps } from "./scenes";

// Every screen in these reels is a real screenshot of ForgeForm:
// console shots from website/assets/shots (dark), phone shots from
// store/screenshots/out. Copy only claims what the product ships.

export type Lang = "en" | "de";
type L = Record<Lang, string>;

type Scene =
  | { kind: "hook"; frames: number; kicker?: L; text: L; strike?: Record<Lang, string[]> }
  | ({ kind: "shot"; frames: number; shot: string; title: L; sub?: L } & Pick<ShotProps, "card" | "from" | "to" | "mark" | "markAt" | "stamp">)
  | { kind: "chat"; frames: number; title: L; name: string; messages: { text: L; me?: boolean }[] }
  | { kind: "stack"; frames: number; title: L; panels: [PanelDef, PanelDef] }
  | { kind: "list"; frames: number; title: L; items: { text: L; tag?: L }[]; numbered?: boolean }
  | { kind: "consent"; frames: number; title: L; sub?: L }
  | { kind: "cta"; frames: number; audience: "trainer" | "trainee"; foot?: L };

type PanelDef = { shot: string; rect: [number, number, number, number]; height: number; label: L };

export type ReelDef = { id: string; audience: "trainer" | "trainee"; scenes: Scene[] };

// Natural sizes; the German programme library is taller (longer labels).
const SIZES: Record<string, Record<Lang, [number, number]>> = {
  "console/dashboard.webp": { en: [2560, 1600], de: [2560, 1600] },
  "console/checkin.webp": { en: [1440, 1440], de: [1440, 1440] },
  "console/session-review.webp": { en: [2080, 1166], de: [2080, 1166] },
  "console/nutrition.webp": { en: [2080, 1230], de: [2080, 1230] },
  "console/programmes.webp": { en: [2080, 1148], de: [2080, 1232] },
  "console/chat.webp": { en: [824, 569], de: [824, 569] },
  "console/client-trends.webp": { en: [1440, 885], de: [1440, 885] },
  "console/client-app.webp": { en: [780, 626], de: [780, 626] },
};
const PHONE: [number, number] = [1080, 2280];

export const sizeOf = (shot: string, lang: Lang): [number, number] =>
  shot.startsWith("phone/") ? PHONE : SIZES[shot][lang];

export const srcOf = (shot: string, lang: Lang) => {
  const [dir, file] = shot.split("/");
  return `${dir}/${lang}/${file}`;
};

const PHONE_CARD: [number, number] = [700, 1100];
const PHONE_TOP: [number, number, number, number] = [0, 0, 1, 0.74];
const REVIEW_CARD: [number, number] = [960, 780];

// The client's join step, word for word from intl_en.arb / intl_de.arb
// (joinTrainerTitle, joinTrainerDisclosure, joinTrainerConsentCheckbox,
// joinTrainerAction). Change them here when the app's wording changes.
export const CONSENT: Record<Lang, { heading: string; disclosure: string; checkbox: string; button: string }> = {
  en: {
    heading: "Join a Trainer",
    disclosure:
      "Your trainer will be able to see: your workouts and session history, including the notes you write on exercises; your weight and body measurements; your progress photos, including those taken before you joined; your food log with nutrients; your weekly check-ins, with sleep and energy scores; and your chat with them. They can also set your calorie targets, plans and meals. If their plan includes Pro, you get it while you are on their roster. You can leave at any time in Settings.",
    checkbox: "I agree that my trainer can see and use all of this.",
    button: "Join Trainer",
  },
  de: {
    heading: "Trainer beitreten",
    disclosure:
      "Dein Trainer kann sehen: deine Trainings und den Verlauf, einschließlich deiner Notizen zu Übungen; dein Gewicht und deine Körpermaße; deine Fortschrittsfotos, auch die von vor deinem Beitritt; dein Ernährungstagebuch mit Nährwerten; deine wöchentlichen Check-ins mit Schlaf- und Energiewerten; und euren Chat. Er kann außerdem deine Kalorienziele, Pläne und Mahlzeiten festlegen. Wenn sein Tarif Pro enthält, bekommst du Pro, solange du auf seiner Liste stehst. Du kannst jederzeit in den Einstellungen austreten.",
    checkbox: "Ich willige ein, dass mein Trainer all das sehen und nutzen darf.",
    button: "Trainer beitreten",
  },
};

export const CTA: Record<"trainer" | "trainee", Record<Lang, CtaProps>> = {
  trainer: {
    en: { line: "The workspace for coaches.", action: "forgeform.de", foot: "Free for 3 clients. No card needed." },
    de: { line: "Der Arbeitsplatz für Coaches.", action: "forgeform.de", foot: "Kostenlos für 3 Kunden. Ohne Karte." },
  },
  trainee: {
    en: { line: "Training, food and progress.\nOne app.", action: "Free on Google Play", foot: "iPhone? It runs in your browser." },
    de: { line: "Training, Ernährung, Fortschritt.\nEine App.", action: "Kostenlos bei Google Play", foot: "iPhone? Läuft im Browser." },
  },
};

// Rects are [x, y, w, h] as fractions of the screenshot, measured on a
// grid over the English capture; the German one shares the layout.
export const REELS: ReelDef[] = [
  // ── Trainers ─────────────────────────────────────────────
  {
    id: "Coach-SundayCheckins",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 75,
        kicker: { en: "Sunday, 9 pm", de: "Sonntag, 21 Uhr" },
        text: { en: "Still reading\n*check-ins*\none by one?", de: "Immer noch\n*Check-ins*\neinzeln lesen?" },
      },
      {
        kind: "shot",
        frames: 120,
        shot: "console/checkin.webp",
        title: { en: "They arrive\n*filled in*", de: "Sie kommen\n*ausgefüllt* an" },
        sub: { en: "From what the client actually logged.", de: "Aus dem, was der Kunde wirklich geloggt hat." },
        card: [960, 960],
        from: [0, 0, 1, 1],
        to: [0.04, 0.08, 0.92, 0.58],
        mark: [0.045, 0.3, 0.91, 0.34],
        markAt: 40,
      },
      {
        kind: "shot",
        frames: 105,
        shot: "console/checkin.webp",
        title: { en: "Read the note.\n*Mark reviewed.*", de: "Notiz lesen.\n*Erledigt.*" },
        sub: { en: "Sessions, calories, protein days, weight trend: already there.", de: "Einheiten, Kalorien, Protein-Tage, Gewichtstrend: schon da." },
        card: [960, 720],
        from: [0, 0.45, 1, 0.55],
        to: [0.03, 0.66, 0.62, 0.33],
        mark: [0.045, 0.895, 0.255, 0.07],
        markAt: 50,
      },
      {
        kind: "shot",
        frames: 105,
        shot: "console/dashboard.webp",
        title: { en: "Who needs you\n*this week*", de: "Wer dich diese\nWoche *braucht*" },
        sub: { en: "Your whole roster on one screen.", de: "Alle Kunden auf einem Screen." },
        card: [960, 800],
        from: [0.17, 0, 0.83, 1],
        to: [0.2, 0.24, 0.53, 0.4],
        mark: [0.21, 0.275, 0.51, 0.065],
        markAt: 45,
      },
      { kind: "cta", frames: 90, audience: "trainer" },
    ],
  },
  {
    id: "Coach-DidTheyTrain",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 75,
        kicker: { en: "Client: \u201CTrained 4 times!\u201D", de: "Kunde: \u201E4-mal trainiert!\u201C" },
        text: { en: "*Did they?*", de: "*Wirklich?*" },
      },
      {
        kind: "shot",
        frames: 120,
        shot: "console/session-review.webp",
        title: { en: "Every set\n*they logged*", de: "Jeder Satz,\n*den sie loggen*" },
        sub: { en: "Weight, reps and RPE, set by set.", de: "Gewicht, Wdh. und RPE, Satz für Satz." },
        card: REVIEW_CARD,
        from: [0.3, 0, 0.7, 1],
        to: [0.36, 0.5, 0.61, 0.46],
        mark: [0.365, 0.535, 0.6, 0.41],
        markAt: 50,
      },
      {
        kind: "shot",
        frames: 105,
        shot: "console/client-trends.webp",
        title: { en: "Adherence and\n*weight trend*", de: "Trainingstreue und\n*Gewichtstrend*" },
        sub: { en: "No screenshots sent over WhatsApp.", de: "Keine Screenshots per WhatsApp." },
        card: [960, 700],
        from: [0, 0, 1, 1],
        to: [0, 0, 0.68, 0.55],
        mark: [0.015, 0.01, 0.32, 0.265],
        markAt: 35,
      },
      { kind: "cta", frames: 90, audience: "trainer" },
    ],
  },
  {
    id: "Coach-BuildOnce",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 75,
        text: { en: "Writing the\nsame plan for\n*every client?*", de: "Den gleichen\nPlan für\n*jeden Kunden?*" },
      },
      {
        kind: "shot",
        frames: 110,
        shot: "console/programmes.webp",
        title: { en: "Build it\n*once*", de: "Einmal\n*bauen*" },
        sub: { en: "Days, exercises and sets, saved in your library.", de: "Tage, Übungen und Sätze, gespeichert in deiner Bibliothek." },
        card: [960, 760],
        from: [0, 0, 1, 1],
        to: [0.3, 0.36, 0.5, 0.4],
        mark: [0.315, 0.42, 0.225, 0.3],
        markAt: 45,
      },
      {
        kind: "shot",
        frames: 100,
        shot: "console/programmes.webp",
        title: { en: "Assign a copy\n*to each client*", de: "Jedem Kunden\n*eine Kopie*" },
        sub: { en: "Adjust one without touching the rest.", de: "Einen anpassen, ohne die anderen zu ändern." },
        card: [960, 600],
        from: [0.3, 0, 0.7, 0.6],
        to: [0.62, 0.12, 0.37, 0.3],
        mark: [0.74, 0.205, 0.215, 0.11],
        markAt: 30,
      },
      {
        kind: "shot",
        frames: 100,
        shot: "console/chat.webp",
        title: { en: "Then coach\n*in the same place*", de: "Dann coachen,\n*am selben Ort*" },
        sub: { en: "End-to-end encrypted chat.", de: "Ende-zu-Ende-verschlüsselter Chat." },
        card: [960, 700],
        from: [0, 0, 1, 1],
        to: [0, 0.1, 1, 0.6],
      },
      { kind: "cta", frames: 90, audience: "trainer" },
    ],
  },
  {
    id: "Coach-OneScreen",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 105,
        strike: {
          en: ["WhatsApp", "Spreadsheets", "Their tracking app", "Your notes"],
          de: ["WhatsApp", "Excel-Tabellen", "Ihre Tracking-App", "Deine Notizen"],
        },
        text: { en: "*One* workspace.", de: "*Ein* Arbeitsplatz." },
      },
      {
        kind: "shot",
        frames: 95,
        shot: "console/dashboard.webp",
        title: { en: "Roster and\n*weekly KPIs*", de: "Kundenliste und\n*Wochen-KPIs*" },
        card: [960, 800],
        from: [0.17, 0, 0.83, 1],
        to: [0.2, 0.08, 0.53, 0.3],
        mark: [0.21, 0.11, 0.51, 0.155],
        markAt: 35,
      },
      {
        kind: "shot",
        frames: 95,
        shot: "console/nutrition.webp",
        title: { en: "Nutrition\n*they logged today*", de: "Ernährung,\n*heute geloggt*" },
        sub: { en: "Separate targets for rest days.", de: "Eigene Ziele für Ruhetage." },
        card: [960, 800],
        from: [0, 0, 1, 1],
        to: [0.02, 0.15, 0.36, 0.85],
        mark: [0.025, 0.665, 0.335, 0.32],
        markAt: 40,
      },
      {
        kind: "shot",
        frames: 95,
        shot: "console/session-review.webp",
        title: { en: "Every session\n*reviewed*", de: "Jede Einheit\n*im Blick*" },
        card: REVIEW_CARD,
        from: [0, 0.1, 0.6, 0.9],
        to: [0, 0.15, 0.6, 0.85],
      },
      { kind: "cta", frames: 90, audience: "trainer" },
    ],
  },
  // ── Trainees ─────────────────────────────────────────────
  {
    id: "Gym-NotesApp",
    audience: "trainee",
    scenes: [
      {
        kind: "hook",
        frames: 75,
        text: { en: "Still logging\nsets in your\n*Notes app?*", de: "Sätze immer\nnoch in der\n*Notizen-App?*" },
      },
      {
        kind: "shot",
        frames: 115,
        shot: "phone/workout.png",
        title: { en: "Last time,\n*right there*", de: "Letztes Mal,\n*direkt da*" },
        sub: { en: "Beat it by one rep.", de: "Schlag es um eine Wiederholung." },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.05, 0.18, 0.9, 0.5],
        mark: [0.23, 0.365, 0.72, 0.095],
        markAt: 40,
      },
      {
        kind: "shot",
        frames: 100,
        shot: "phone/plan.png",
        title: { en: "Your plan\n*on the calendar*", de: "Dein Plan\n*im Kalender*" },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.05, 0.3, 0.9, 0.6],
        mark: [0.1, 0.665, 0.85, 0.19],
        markAt: 40,
      },
      {
        kind: "shot",
        frames: 100,
        shot: "phone/library.png",
        title: { en: "870+ exercises\n*built in*", de: "870+ Übungen\n*eingebaut*" },
        sub: { en: "Or add your own.", de: "Oder eigene anlegen." },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0, 0.1, 1, 0.7],
      },
      { kind: "cta", frames: 90, audience: "trainee" },
    ],
  },
  {
    id: "Gym-ScanIt",
    audience: "trainee",
    scenes: [
      {
        kind: "hook",
        frames: 60,
        text: { en: "Scan it.\n*Logged.*", de: "Scannen.\n*Geloggt.*" },
      },
      {
        kind: "shot",
        frames: 90,
        shot: "phone/scanner.png",
        title: { en: "Point at\n*the barcode*", de: "Auf den\n*Barcode* halten" },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.1, 0.3, 0.8, 0.45],
        mark: [0.115, 0.465, 0.77, 0.14],
        markAt: 25,
      },
      {
        kind: "shot",
        frames: 100,
        shot: "phone/scanned.png",
        title: { en: "Calories and\n*macros, done*", de: "Kalorien und\n*Makros, fertig*" },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.03, 0.08, 0.94, 0.65],
        mark: [0.035, 0.4, 0.92, 0.29],
        markAt: 35,
      },
      {
        kind: "shot",
        frames: 100,
        shot: "phone/diary.png",
        title: { en: "Your day\n*at a glance*", de: "Dein Tag\n*auf einen Blick*" },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.03, 0.05, 0.94, 0.6],
        mark: [0.04, 0.095, 0.91, 0.29],
        markAt: 35,
      },
      { kind: "cta", frames: 90, audience: "trainee" },
    ],
  },
  {
    id: "Gym-WithACoach",
    audience: "trainee",
    scenes: [
      {
        kind: "hook",
        frames: 75,
        kicker: { en: "Training with a coach?", de: "Mit Coach am Trainieren?" },
        text: { en: "Stop sending\n*screenshots.*", de: "Schluss mit\n*Screenshots.*" },
      },
      {
        kind: "shot",
        frames: 105,
        shot: "phone/workout.png",
        title: { en: "You log\n*your sets*", de: "Du loggst\n*deine Sätze*" },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.05, 0.3, 0.9, 0.5],
        mark: [0.03, 0.49, 0.92, 0.17],
        markAt: 35,
      },
      {
        kind: "shot",
        frames: 110,
        shot: "console/session-review.webp",
        title: { en: "Your coach\n*sees them*", de: "Dein Coach\n*sieht sie*" },
        sub: { en: "Only while you train together.", de: "Nur solange ihr zusammen trainiert." },
        card: REVIEW_CARD,
        from: [0.3, 0, 0.7, 1],
        to: [0.36, 0.5, 0.61, 0.46],
        mark: [0.365, 0.535, 0.6, 0.41],
        markAt: 40,
      },
      {
        kind: "shot",
        frames: 105,
        shot: "console/client-app.webp",
        title: { en: "Targets set\n*by your coach*", de: "Ziele von\n*deinem Coach*" },
        card: [960, 770],
        from: [0, 0, 1, 1],
        to: [0, 0.4, 1, 0.6],
        mark: [0.04, 0.7, 0.92, 0.28],
        markAt: 35,
      },
      { kind: "cta", frames: 90, audience: "trainee" },
    ],
  },
  // ── Personal trainers: formats from the second research round ──────
  // (reports/Effective fitness app reels for PTs.md)
  {
    // The feature is the hook: the product is on screen from frame 0.
    id: "PT-FilledItself",
    audience: "trainer",
    scenes: [
      {
        kind: "shot",
        frames: 150,
        shot: "console/checkin.webp",
        title: { en: "This check-in\n*filled itself in.*", de: "Der Check-in?\n*Schon ausgefüllt.*" },
        sub: { en: "Sessions, calories, protein days, weight: from the client's own logs.", de: "Einheiten, Kalorien, Protein-Tage, Gewicht: aus den Logs des Kunden." },
        card: [960, 900],
        from: [0.03, 0.05, 0.94, 0.62],
        to: [0.03, 0.08, 0.94, 0.58],
        mark: [0.045, 0.3, 0.91, 0.34],
        markAt: 36,
      },
      {
        kind: "shot",
        frames: 95,
        shot: "console/checkin.webp",
        title: { en: "You read the note.\n*That's it.*", de: "Du liest die Notiz.\n*Fertig.*" },
        card: [960, 720],
        from: [0, 0.45, 1, 0.55],
        to: [0.03, 0.66, 0.62, 0.33],
        mark: [0.045, 0.895, 0.255, 0.07],
        markAt: 36,
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
  {
    // Claim, then the data. The punchline is the product, not the client.
    id: "PT-AteClean",
    audience: "trainer",
    scenes: [
      {
        kind: "chat",
        frames: 75,
        title: { en: "The check-in says:", de: "Im Check-in steht:" },
        name: "Lena Hoffmann",
        messages: [{ text: { en: "Ate clean all week!", de: "Hab die ganze Woche sauber gegessen!" } }],
      },
      {
        kind: "shot",
        frames: 110,
        shot: "console/nutrition.webp",
        title: { en: "The food diary\n*says this.*", de: "Das Ernährungs-\ntagebuch *sagt das.*" },
        sub: { en: "Logged by the client, against your targets.", de: "Vom Kunden geloggt, gegen deine Ziele." },
        card: [960, 800],
        from: [0, 0, 1, 1],
        to: [0.02, 0.15, 0.36, 0.85],
        mark: [0.025, 0.19, 0.33, 0.44],
        markAt: 40,
      },
      {
        kind: "shot",
        frames: 100,
        shot: "console/nutrition.webp",
        title: { en: "No guessing.\n*Adjust the targets.*", de: "Kein Raten.\n*Ziele anpassen.*" },
        sub: { en: "Separate numbers for rest days.", de: "Eigene Werte für Ruhetage." },
        card: [960, 640],
        from: [0, 0.5, 0.5, 0.5],
        to: [0.02, 0.65, 0.35, 0.34],
        mark: [0.025, 0.665, 0.335, 0.32],
        markAt: 35,
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
  {
    // The churn signal coaches describe: logging stops before the client quits.
    id: "PT-QuietClient",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 80,
        text: { en: "Clients don't\njust quit.\nThey go *quiet*\nfirst.", de: "Kunden gehen\nnicht einfach.\nSie werden\nerst *still.*" },
      },
      {
        kind: "shot",
        frames: 110,
        shot: "console/dashboard.webp",
        title: { en: "See it\n*on your roster*", de: "Du siehst es\n*in der Kundenliste*" },
        sub: { en: "Adherence and last log, for every client.", de: "Trainingstreue und letzter Log, für jeden Kunden." },
        card: [960, 760],
        from: [0.17, 0, 0.83, 1],
        to: [0.2, 0.58, 0.3, 0.25],
        mark: [0.213, 0.627, 0.247, 0.163],
        markAt: 45,
      },
      {
        kind: "chat",
        frames: 90,
        title: { en: "Reach out\n*the same day*", de: "Am selben Tag\n*nachfragen*" },
        name: "Marco Silva",
        messages: [
          { me: true, text: { en: "Hey Marco, missed you in the log this week. All good?", de: "Hey Marco, diese Woche nichts geloggt. Alles okay bei dir?" } },
        ],
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
  {
    // "A day in the life of an online coach", one screen per time stamp.
    id: "PT-DayInCoaching",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 55,
        kicker: { en: "Online coach", de: "Online-Coach" },
        text: { en: "A day in\n*15 seconds.*", de: "Ein Tag in\n*15 Sekunden.*" },
      },
      {
        kind: "shot",
        frames: 85,
        stamp: "07:30",
        shot: "console/dashboard.webp",
        title: { en: "Coffee.\n*Roster.*", de: "Kaffee.\n*Kundenliste.*" },
        card: [960, 760],
        from: [0.17, 0, 0.83, 1],
        to: [0.2, 0.24, 0.53, 0.4],
        mark: [0.21, 0.275, 0.51, 0.065],
        markAt: 35,
      },
      {
        kind: "shot",
        frames: 85,
        stamp: "12:15",
        shot: "console/chat.webp",
        title: { en: "Lena's shoulder.\n*Answered.*", de: "Lenas Schulter.\n*Beantwortet.*" },
        card: [960, 700],
        from: [0, 0, 1, 1],
        to: [0, 0.1, 1, 0.6],
      },
      {
        kind: "shot",
        frames: 85,
        stamp: "18:00",
        shot: "console/session-review.webp",
        title: { en: "Today's sessions,\n*set by set.*", de: "Heute trainiert:\n*Satz für Satz.*" },
        card: [960, 760],
        from: [0.3, 0, 0.7, 1],
        to: [0.36, 0.5, 0.61, 0.46],
        mark: [0.365, 0.535, 0.6, 0.41],
        markAt: 35,
      },
      {
        kind: "shot",
        frames: 90,
        stamp: "21:00",
        shot: "console/checkin.webp",
        title: { en: "Check-ins?\n*Already filled in.*", de: "Check-ins?\n*Schon ausgefüllt.*" },
        card: [960, 860],
        from: [0, 0, 1, 1],
        to: [0.04, 0.08, 0.92, 0.58],
        mark: [0.045, 0.3, 0.91, 0.34],
        markAt: 35,
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
  {
    // Client's view and coach's view of the same data.
    id: "PT-BothSides",
    audience: "trainer",
    scenes: [
      {
        kind: "stack",
        frames: 120,
        title: { en: "They log a set.\n*You see it.*", de: "Kunde loggt.\n*Du siehst es.*" },
        panels: [
          { shot: "phone/workout.png", rect: [0.02, 0.37, 0.96, 0.27], height: 420, label: { en: "Client's app", de: "App des Kunden" } },
          { shot: "console/session-review.webp", rect: [0.365, 0.52, 0.6, 0.42], height: 420, label: { en: "Your console", de: "Deine Konsole" } },
        ],
      },
      {
        kind: "stack",
        frames: 120,
        title: { en: "You set targets.\n*They see them.*", de: "Du setzt Ziele.\n*Ihre App zeigt sie.*" },
        panels: [
          { shot: "console/nutrition.webp", rect: [0.02, 0.66, 0.34, 0.33], height: 420, label: { en: "Your console", de: "Deine Konsole" } },
          { shot: "console/client-app.webp", rect: [0.02, 0.55, 0.96, 0.43], height: 420, label: { en: "Client's app", de: "App des Kunden" } },
        ],
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
  // ── Personal trainers: the angles the first two rounds left open ──
  {
    // Health data: only what the code guarantees. No hosting-region claim:
    // the database host is not recorded (docs/legal-compliance-eu-de.md §3).
    id: "PT-Privacy",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 75,
        text: { en: "Your clients'\nhealth data.\n*Who sees it?*", de: "Gesundheits-\ndaten deiner\nKunden.\n*Wer sieht sie?*" },
      },
      {
        kind: "consent",
        frames: 120,
        title: { en: "Clients agree\n*first.*", de: "Kunden stimmen\n*zuerst zu.*" },
        sub: { en: "In their app, before you see anything.", de: "In ihrer App, bevor du etwas siehst." },
      },
      {
        kind: "list",
        frames: 120,
        title: { en: "Built in:", de: "Eingebaut:" },
        items: [
          { text: { en: "Chat is end-to-end encrypted.", de: "Der Chat ist Ende-zu-Ende-verschlüsselt." } },
          { text: { en: "You see their data only while they're your client.", de: "Du siehst Daten nur, solange sie deine Kunden sind." } },
          { text: { en: "Clients can leave at any time.", de: "Kunden können jederzeit austreten." } },
          { text: { en: "On phones, the app's data is stored encrypted.", de: "Auf dem Handy sind die App-Daten verschlüsselt." } },
        ],
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
  {
    // Paid plans give Pro to every active client (docs/trainer-licensing.md).
    id: "PT-ProIncluded",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 75,
        kicker: { en: "On every paid plan", de: "In jedem bezahlten Tarif" },
        text: { en: "Every client\ngets *Pro.*", de: "Jeder Kunde\nbekommt *Pro.*" },
      },
      {
        kind: "shot",
        frames: 105,
        shot: "phone/progress.png",
        title: { en: "Progress charts\n*for every client*", de: "Fortschritts-\ngrafiken *für alle*" },
        sub: { en: "Pro, for as long as they're on your roster.", de: "Pro, solange sie auf deiner Liste stehen." },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.03, 0.12, 0.94, 0.76],
      },
      {
        kind: "list",
        frames: 110,
        title: { en: "Also in Pro:", de: "Auch in Pro:" },
        items: [
          { text: { en: "Personal bests for every exercise", de: "Bestleistungen für jede Übung" } },
          { text: { en: "Body measurements", de: "Körpermaße" } },
          { text: { en: "Vitamins and minerals", de: "Vitamine und Mineralstoffe" } },
          { text: { en: "An adaptive calorie target", de: "Ein adaptives Kalorienziel" } },
        ],
      },
      {
        kind: "cta",
        frames: 80,
        audience: "trainer",
        foot: { en: "Pro for clients on every paid plan.", de: "Pro für Kunden in jedem bezahlten Tarif." },
      },
    ],
  },
  {
    // The licensing rules that remove the risk (docs/trainer-licensing.md).
    id: "PT-NoRisk",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 70,
        text: { en: "Try it with\n*real clients.*", de: "Teste es mit\n*echten Kunden.*" },
      },
      {
        kind: "list",
        frames: 140,
        title: { en: "No risk:", de: "Ohne Risiko:" },
        items: [
          { text: { en: "Free for 3 clients", de: "Kostenlos für 3 Kunden" } },
          { text: { en: "No card needed", de: "Keine Karte nötig" } },
          { text: { en: "Over your limit? Nobody is removed.", de: "Über dem Limit? Niemand wird entfernt." } },
          { text: { en: "Plan ends? Read-only. Nothing is deleted.", de: "Tarif endet? Nur lesen. Nichts wird gelöscht." } },
        ],
      },
      {
        kind: "shot",
        frames: 95,
        shot: "console/dashboard.webp",
        title: { en: "Invite your\n*first client*", de: "Lade deinen\n*ersten Kunden* ein" },
        sub: { en: "By code or link.", de: "Per Code oder Link." },
        card: [960, 760],
        from: [0.17, 0, 0.83, 1],
        to: [0.6, 0.3, 0.38, 0.22],
        mark: [0.8, 0.37, 0.083, 0.065],
        markAt: 40,
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
  {
    // Custom check-in questions (docs/trainer-weekly-check-in.md §14).
    id: "PT-YourQuestions",
    audience: "trainer",
    scenes: [
      {
        kind: "list",
        frames: 120,
        numbered: true,
        title: { en: "Your check-in.\n*Your questions.*", de: "Dein Check-in.\n*Deine Fragen.*" },
        items: [
          { text: { en: "How was your energy this week?", de: "Wie war deine Energie diese Woche?" }, tag: { en: "1–5", de: "1–5" } },
          { text: { en: "How did you sleep this week?", de: "Wie hast du diese Woche geschlafen?" }, tag: { en: "1–5", de: "1–5" } },
          { text: { en: "Did you hit your step goal?", de: "Hast du dein Schrittziel geschafft?" }, tag: { en: "Yes/No", de: "Ja/Nein" } },
          { text: { en: "Anything your coach should know?", de: "Gibt es etwas, das dein Coach wissen sollte?" }, tag: { en: "Text", de: "Text" } },
        ],
      },
      {
        kind: "shot",
        frames: 115,
        shot: "console/checkin.webp",
        title: { en: "Answers arrive\n*with the numbers*", de: "Antworten,\n*mit den Zahlen*" },
        sub: { en: "Up to 10 questions: ratings, yes/no or text.", de: "Bis zu 10 Fragen: Bewertung, Ja/Nein oder Text." },
        card: [960, 620],
        from: [0, 0.2, 1, 0.6],
        to: [0.03, 0.64, 0.94, 0.26],
        mark: [0.045, 0.668, 0.91, 0.205],
        markAt: 40,
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
  {
    // Trainers switch only if clients will use the app: show the client side.
    id: "PT-ClientsUseIt",
    audience: "trainer",
    scenes: [
      {
        kind: "hook",
        frames: 80,
        text: { en: "A coaching app\nonly works if\nclients *use it.*", de: "Eine App hilft\nnur, wenn\nKunden sie\n*nutzen.*" },
      },
      {
        kind: "shot",
        frames: 95,
        shot: "phone/workout.png",
        title: { en: "Last time,\n*during every set*", de: "Letztes Mal,\n*bei jedem Satz*" },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.05, 0.18, 0.9, 0.5],
        mark: [0.23, 0.365, 0.72, 0.095],
        markAt: 35,
      },
      {
        kind: "shot",
        frames: 85,
        shot: "phone/scanner.png",
        title: { en: "Food? Scan\n*the barcode.*", de: "Essen? Barcode\n*scannen.*" },
        card: PHONE_CARD,
        from: PHONE_TOP,
        to: [0.1, 0.3, 0.8, 0.45],
        mark: [0.115, 0.465, 0.77, 0.14],
        markAt: 30,
      },
      {
        kind: "shot",
        frames: 95,
        shot: "console/client-app.webp",
        title: { en: "Your targets,\n*in their app*", de: "Deine Ziele,\n*in ihrer App*" },
        card: [960, 770],
        from: [0, 0, 1, 1],
        to: [0, 0.4, 1, 0.6],
        mark: [0.04, 0.7, 0.92, 0.28],
        markAt: 35,
      },
      { kind: "cta", frames: 80, audience: "trainer" },
    ],
  },
];
