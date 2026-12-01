import type { AudioConfig } from '../audio/config';
import { M, R } from '../regions';
import type { InfoReel } from './types';

// German reels, made for TikTok first (docs/marketing/video-engine.md §13–15): the viewer's own
// problem in the first second, then the app solving it, no narrator, about 20 seconds.
// Food values are BLS per-100 g figures from the app's own list (fittnes_tracker/assets/data/
// verified_foods_de.json), scaled to the portion; qa.mjs recomputes them from that file.
// App screens show the seeded demo accounts and say so. Opinions are worded as opinions.
const SOLO = '#fitness #krafttraining #gym #ernährung #fitnesstipps';
const COACH = '#personaltrainer #onlinecoaching #fitnesscoach #coaching';

// The owner accepted these reels silent (no narrator, no music; HANDOVER.md, §13–15), so each keeps
// voice and music off; the effects stay. Their voice-over scripts are in narration.de.ts, ready to
// switch on in Studio once the audio exists. The profile and category are what a voiced cut would use.
const QUIET = { voiceoverEnabled: false, musicEnabled: false } as const;
const FOR_COACHES: Partial<AudioConfig> = { ...QUIET, voiceProfile: 'conversational', // Felix: the owner's pick by ear (1 Dec)
  musicCategory: 'corporate-technology', musicTrack: 'coach-focus' };
const FOR_USERS: Partial<AudioConfig> = { ...QUIET, voiceProfile: 'energetic-female', musicCategory: 'energetic', musicTrack: 'gym-drive' };
const TEACHING: Partial<AudioConfig> = { ...QUIET, voiceProfile: 'conversational', musicCategory: 'ambient', musicTrack: 'kitchen-lofi' };
// Training reels under the lessons' voice take the gym track (the owner asked for music that fits, 1 Dec 2026).
const TRAINING: Partial<AudioConfig> = { ...TEACHING, musicTrack: 'gym-drive' };

export const REELS_DE: InfoReel[] = [
  // ───────────── For coaches: problem first, no narrator (§13) ─────────────
  {
    id: 'sonntag-checkins', lang: 'de', title: 'Sonntag, 17 Check-ins', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Check-ins', tag: 'am Sonntag', vo: 'Oder so:' },
    hooks: ['POV: Sonntag, 20 Uhr. {r:17 Check-ins} offen.', 'Dein Sonntag als Coach?', 'Check-ins lesen bis {r:Mitternacht}?'],
    pain: ['Check-in · Markus: „Gewicht? Hab ich vergessen“', 'Check-in · Lena: 4 Screenshots', 'Check-in · Tom: noch nichts', 'Check-in · Priya: „Kalorien so ca. 1.800?“', 'Tabelle · Gewichte_KW47.xlsx', 'Formular · 12 neue Antworten'],
    chapters: [
      { heading: 'Teil 1', tag: 'Check-ins', steps: [
        { vo: 'Alle Check-ins in einem Eingang. Wer fertig ist, wer noch fehlt.', item: { kind: 'screen', shot: 'console-mobile/check-ins.png', focus: M.inbox } },
        { vo: 'Die Zahlen stehen schon drin.', item: { kind: 'stat', value: '4 von 4', label: 'Einheiten' }, screen: { shot: 'console-mobile/client-sophie.png', focus: M.checkinStats } },
        { vo: 'Aus dem, was dein Kunde die Woche geloggt hat.', line: 'Aus dem, was dein Kunde {y:geloggt} hat.' },
        { vo: 'Du liest nur noch und antwortest.', callout: 'Du liest nur noch.' },
      ] },
    ],
    outro: { ask: 'Wie lange sitzt du sonntags an Check-ins?', sub: '', vo: 'Wie lange sitzt du sonntags an Check-ins?' },
    post: 'Sonntagabend, 17 Check-ins offen, die Hälfte ohne Zahlen. In der ForgeForm Trainer-Konsole kommen Check-ins mit Einheiten, Kalorienschnitt, Tagen im Ziel und Gewichtstrend schon ausgefüllt an, aus dem, was dein Kunde geloggt hat. Link in Bio. ' + COACH,
  },
  {
    id: 'chats-tabellen', lang: 'de', title: 'Coaching in fünf Apps', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Ein Ort', tag: 'statt fünf', vo: 'Alles an einem Ort:' },
    hooks: ['Deine Kunden in {r:5 Chats} und {r:3 Tabellen}?', 'Ab {r:15 Kunden} wird es chaotisch', 'Wo war nochmal Markus\u2019 Plan?'],
    pain: ['Chat · Sophie: „Welcher Plan gilt jetzt?“', 'Tabelle · Pläne_2026_neu (2).xlsx', 'Chat · Daniel: Foto vom Mittagessen', 'Formular · Wochen-Check-in (Kopie)', 'Notiz · Markus Ziele anpassen!!', 'Chat · Lena: „Hast du meine Werte?“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Ein Ort', steps: [
        { vo: 'Alle Kunden auf einem Bildschirm, mit Trainingstreue und letztem Training.', item: { kind: 'screen', shot: 'console-mobile/dashboard.png', focus: M.roster } },
        { vo: 'Ziele pro Kunde, auf Wunsch getrennt für Ruhetage.', item: { kind: 'screen', shot: 'console-mobile/nutrition.png', focus: M.targets } },
        { vo: 'Jeder Satz, den dein Kunde loggt.', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sets } },
        { vo: 'Am Handy und im Browser.', item: { kind: 'screen', shot: 'console-desktop/dashboard.png', focus: R.roster } },
      ] },
    ],
    outro: { ask: 'Wie viele Apps nutzt du gerade fürs Coaching?', sub: '', vo: 'Wie viele Apps nutzt du gerade fürs Coaching?' },
    post: 'Chats, Tabellen, Formulare: irgendwann weißt du nicht mehr, wo was steht. In der ForgeForm Trainer-Konsole hast du Kunden, Ziele, Pläne und jeden geloggten Satz an einem Ort, am Handy und im Browser. Link in Bio. ' + COACH,
  },
  {
    id: 'stille-kuendigung', lang: 'de', title: 'Kunden, die leise gehen', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Leise Kündigung', tag: 'erkennen', vo: 'So siehst du es vorher:' },
    hooks: ['Er kündigt nicht. Er {r:verschwindet}.', 'Das merkst du immer {r:zu spät}', 'Er sagt nichts. {y:Die Zahlen schon.}'],
    pain: ['Letztes Training · vor 12 Tagen', 'Check-in · keine Antwort', 'Essen geloggt · 3 von 14 Tagen', 'Chat · gelesen, keine Antwort', 'Tom: „Sorry, war viel los“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Signale', steps: [
        { vo: 'Die Trainingstreue fällt.', item: { kind: 'stat', value: '34 %', label: 'Trainingstreue, 28 Tage' }, screen: { shot: 'console-mobile/client-tom.png', focus: M.tomAdherence } },
        { vo: 'Der Check-in bleibt aus.', item: { kind: 'screen', shot: 'console-mobile/client-tom.png', focus: M.tomWaiting } },
        { vo: 'Im Roster siehst du es auf einen Blick.', item: { kind: 'screen', shot: 'console-mobile/dashboard.png', focus: M.roster } },
        { vo: 'Heute anschreiben, nicht nächsten Monat.', callout: 'Heute anschreiben.' },
      ] },
    ],
    outro: { ask: 'Woran merkst du, dass ein Kunde abspringt?', sub: '', vo: 'Woran merkst du, dass ein Kunde abspringt?' },
    post: 'Kunden kündigen selten laut. Erst fällt die Trainingstreue, dann bleibt der Check-in aus. In der ForgeForm Trainer-Konsole siehst du beides, bevor es zu spät ist. Link in Bio. ' + COACH,
  },
  {
    id: 'onboarding-schnell', lang: 'de', title: 'Onboarding ohne PDF', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Onboarding', tag: 'in 3 Schritten', vo: 'Oder in drei Schritten:' },
    hooks: ['Onboarding ohne {r:PDF}, Formular und E-Mail', 'Neuer Kunde. Und jetzt {r:10 Mails}?', 'So startet ein Kunde {y:heute}'],
    pain: ['E-Mail · Anamnesebogen.pdf', 'E-Mail · Trainingsplan_v3.pdf', 'Formular · Ernährung (17 Fragen)', 'Chat · „Wo finde ich den Plan?“', 'E-Mail · Re: Re: Re: Ziele'],
    chapters: [
      { heading: 'Teil 1', tag: 'Onboarding', steps: [
        { vo: 'Einladen: ein Link, dein Kunde tritt in seiner App bei.', item: { kind: 'screen', shot: 'console-mobile/invite.png', focus: M.inviteSheet } },
        { vo: 'Ziele setzen: Kalorien und Makros.', item: { kind: 'screen', shot: 'console-mobile/nutrition.png', focus: M.targets } },
        { vo: 'Plan zuweisen: aus deiner Bibliothek.', item: { kind: 'screen', shot: 'console-mobile/programmes.png', focus: M.programme } },
        { vo: 'Fertig in drei Schritten.', callout: 'Fertig in 3 Schritten.' },
      ] },
    ],
    outro: { ask: 'Was nervt dich beim Onboarding am meisten?', sub: '', vo: 'Was nervt dich beim Onboarding am meisten?' },
    post: 'Neuer Online-Kunde ohne PDF-Mails und Formulare: in der ForgeForm Trainer-Konsole einladen (Link oder Code), Kalorien- und Makroziele setzen, Plan aus deiner Bibliothek zuweisen. Link in Bio. ' + COACH,
  },
  {
    id: 'ruhetag-ziele', lang: 'de', title: 'Kalorien am Ruhetag', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Ruhetag', tag: 'zwei Ziele', vo: 'Zwei Ziele, automatisch:' },
    hooks: ['Ruhetag, aber dein Kunde isst wie am {r:Trainingstag}?', 'Ein Kalorienziel für {r:jeden} Tag?', 'Gleiche Kalorien am {r:Ruhetag}?'],
    pain: ['Kunde · „Heute kein Training. Trotzdem 1.850?“', 'Kunde · „Wie viel darf ich am Ruhetag?“', 'Notiz · Ruhetag-Ziele an alle schicken', 'Tabelle · Makros_Training_Ruhetag.xlsx', 'Kunde · „Nur 1.200 gegessen, passt das?“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Ziele', steps: [
        { vo: 'Trainingstag und Ruhetag: zwei Ziele.', item: { kind: 'stat', value: '1.600', label: 'kcal am Ruhetag' }, screen: { shot: 'console-mobile/nutrition.png', focus: M.targets } },
        { vo: 'Die App deines Kunden nimmt automatisch das Ziel des Tages.', item: { kind: 'screen', shot: 'console-mobile/nutrition.png', focus: M.ring } },
        { vo: 'Protein bleibt gleich, die Kohlenhydrate wandern.', line: '{y:Protein} bleibt, {b:Kohlenhydrate} wandern.' },
        { vo: 'Ein Ziel pro Tag, automatisch.', callout: 'Ein Ziel pro Tag.' },
      ] },
    ],
    outro: { ask: 'Ein Ziel oder zwei: wie machst du das?', sub: '', vo: 'Ein Ziel oder zwei: wie machst du das?' },
    post: 'Trainingstag und Ruhetag mit eigenen Kalorienzielen: in der ForgeForm Trainer-Konsole setzt du beide, die App deines Kunden nimmt automatisch das Ziel des Tages. Protein bleibt gleich, die Kohlenhydrate wandern. Link in Bio. ' + COACH,
  },
  {
    id: 'programm-bibliothek', lang: 'de', title: 'Ein Plan, viele Kunden', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Programme', tag: 'einmal bauen', vo: 'Einmal bauen:' },
    hooks: ['Denselben Plan zum {r:10. Mal} abtippen?', 'Copy-paste für jeden {r:neuen Kunden}?', 'Ein Plan. {y:Zwanzig Kunden.}'],
    pain: ['Tabelle · Plan_Oberkoerper_Sophie.xlsx', 'Tabelle · Plan_Oberkoerper_Markus (Kopie).xlsx', 'Tabelle · Plan_Oberkoerper_Lena_v2.xlsx', 'E-Mail · Plan_final_FINAL.pdf', 'Notiz · Daniel: Sätze anpassen'],
    chapters: [
      { heading: 'Teil 1', tag: 'Bibliothek', steps: [
        { vo: 'Ein Programm in deiner Bibliothek.', item: { kind: 'screen', shot: 'console-mobile/programmes.png', focus: M.programme } },
        { vo: 'Jedem Kunden zuweisen, als eigene Kopie.', item: { kind: 'screen', shot: 'console-desktop/programmes.png', focus: R.assignButton } },
        { vo: 'Für einen anpassen, ohne das Original zu ändern.', line: 'Anpassen, {y:ohne} das Original zu ändern.' },
        { vo: 'Einmal bauen, oft zuweisen.', callout: 'Einmal bauen. Oft zuweisen.' },
      ] },
    ],
    outro: { ask: 'Wie viele Pläne baust du jede Woche neu?', sub: '', vo: 'Wie viele Pläne baust du jede Woche neu?' },
    post: 'Ein Programm einmal bauen und jedem Kunden als eigene Kopie zuweisen, die du anpassen kannst, ohne das Original zu ändern: die Programmbibliothek der ForgeForm Trainer-Konsole. Link in Bio. ' + COACH,
  },
  {
    id: 'trainingsrueckblick', lang: 'de', title: '„Lief gut“ reicht nicht', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Trainingsrückblick', tag: 'jeder Satz', vo: 'Oder du siehst jeden Satz:' },
    hooks: ['Kunde schreibt „lief gut“. {r:Und jetzt?}', 'Trainiert er {r:wirklich}?', '„Training war ok.“ Was heißt das?'],
    pain: ['Kunde · „Training lief gut“', 'Kunde · „Bankdrücken war schwer“', 'Kunde · Foto vom Trainingsplan', 'Kunde · „Ich glaub, es waren 70 kg?“', 'Kunde · Sprachnachricht (2:14)'],
    chapters: [
      { heading: 'Teil 1', tag: 'Rückblick', steps: [
        { vo: 'Jede Einheit, gemacht oder nicht.', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sessions } },
        { vo: 'Jeder Satz mit Gewicht, Wiederholungen und RPE.', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sets } },
        { vo: 'Steigt das Gewicht? Du siehst es.', line: 'Steigt das Gewicht? {y:Du siehst es.}' },
        { vo: 'Feedback mit Zahlen.', callout: 'Feedback mit Zahlen.' },
      ] },
    ],
    outro: { ask: 'Woran siehst du, ob ein Kunde Fortschritte macht?', sub: '', vo: 'Woran siehst du, ob ein Kunde Fortschritte macht?' },
    post: '„Lief gut“ sagt dir nichts. In der ForgeForm Trainer-Konsole siehst du jede Einheit und jeden Satz, den dein Kunde loggt: Gewicht, Wiederholungen, RPE. Link in Bio. ' + COACH,
  },
  {
    id: 'konsole-funktionen', lang: 'de', title: 'Die Trainer-Konsole in 20 Sekunden', audience: 'trainers', category: 'product', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Trainer-Konsole', tag: '7 Funktionen', vo: 'Alles in einer Konsole:' },
    hooks: ['Coaching in {r:fünf} verschiedenen Apps?', 'Die Konsole in {y:20 Sekunden}', '7 Funktionen, {y:eine} Konsole'],
    pain: ['Chat · Check-ins', 'Tabelle · Trainingspläne', 'Formular · Ernährung', 'Notiz · Ziele pro Kunde', 'E-Mail · Einladungen'],
    chapters: [
      { heading: 'Teil 1', tag: 'Kunden', steps: [
        { vo: 'Alle Kunden auf einen Blick.', item: { kind: 'screen', shot: 'console-mobile/dashboard.png', focus: M.roster } },
        { vo: 'Check-ins mit Zahlen, schon ausgefüllt.', item: { kind: 'screen', shot: 'console-mobile/client-sophie.png', focus: M.checkinStats } },
        { vo: 'Fortschrittsfotos, mit Datum.', item: { kind: 'screen', shot: 'console-mobile/client-sophie-photos.png', focus: M.photos } },
        { vo: 'Ernährungsziele, auch für Ruhetage.', item: { kind: 'screen', shot: 'console-mobile/nutrition.png', focus: M.targets } },
      ] },
      { heading: 'Teil 2', tag: 'Kontakt', steps: [
        // Chat and the client's side of it (added 1 Dec 2026 at the owner's request): the same thread in both apps is
        // what shows the console and the client app are one system. Typed through both apps (chat is end-to-end encrypted).
        { vo: 'Chat mit jedem Kunden, verschlüsselt.', item: { kind: 'screen', shot: 'console-mobile/chat-sophie.png', focus: M.chat } },
        { vo: 'Direkt verbunden mit der App deiner Kunden.', item: { kind: 'screen', shot: 'client/chat-coach.png', focus: R.clientChat } },
      ] },
      { heading: 'Teil 3', tag: 'Training', steps: [
        { vo: 'Jeder geloggte Satz mit RPE.', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sets } },
        { vo: 'Programme einmal bauen, oft zuweisen.', item: { kind: 'screen', shot: 'console-mobile/programmes.png', focus: M.programme } },
      ] },
    ],
    outro: { ask: 'Welche Funktion fehlt dir noch?', sub: '', vo: 'Welche Funktion fehlt dir noch?' },
    post: 'Die ForgeForm Trainer-Konsole: Kundenübersicht, Check-ins mit ausgefüllten Zahlen, Fortschrittsfotos, Ernährungsziele auch für Ruhetage, verschlüsselter Chat direkt mit der App deiner Kunden, jeder geloggte Satz mit RPE und Programmbibliothek. Am Handy und im Browser. Link in Bio. ' + COACH,
  },
  // ───────────── For people training on their own ─────────────
  {
    id: 'app-funktionen', lang: 'de', title: 'Eine App statt drei', audience: 'independent', category: 'product', series: 'ForgeForm', silent: true, audio: FOR_USERS,
    intro: { title: 'ForgeForm', tag: 'eine App', vo: 'Alles in einer:' },
    hooks: ['Training und Essen in {y:einer} App', 'Schluss mit {r:drei} Fitness-Apps', 'Plan, Sätze, Essen, Gewicht: {y:eine} App'],
    pain: ['App 1 · Trainingsplan', 'App 2 · Kalorien zählen', 'Notizen · Bankdrücken 80 × 8?', 'Screenshot · Waage', 'App 3 · Gewichtsverlauf'],
    chapters: [
      { heading: 'Teil 1', tag: 'Training', steps: [
        { vo: 'Dein Plan im Kalender.', item: { kind: 'screen', shot: 'trainee/plan.png', focus: R.planCalendar } },
        { vo: 'Über jedem Satz: was du letztes Mal geschafft hast.', item: { kind: 'screen', shot: 'trainee/workout.png', focus: R.workoutCard } },
      ] },
      { heading: 'Teil 2', tag: 'Essen', steps: [
        { vo: 'Barcode scannen statt schätzen.', item: { kind: 'screen', shot: 'trainee/scanned.png', focus: R.scannedCard } },
        { vo: 'Kalorien und Makros für den ganzen Tag.', item: { kind: 'screen', shot: 'trainee/diary.png', focus: R.diaryCard } },
        { vo: 'Dein Gewicht als Trend.', item: { kind: 'screen', shot: 'trainee/weight.png', focus: R.weightChart } },
        { vo: 'Eine App statt drei.', callout: 'Eine App statt drei.' },
      ] },
    ],
    outro: { ask: 'Welche Funktion nutzt du am meisten?', sub: '', vo: 'Welche Funktion nutzt du am meisten?' },
    post: 'ForgeForm: Trainingsplan im Kalender, Sätze tracken mit dem letzten Mal direkt darüber, Barcode-Scanner, Ernährungstagebuch mit Makros und Gewichtstrend in einer App. Link in Bio. ' + SOLO,
  },
  {
    id: 'ober-unter-plan', lang: 'de', title: '4-Tage-Split Ober/Unter', audience: 'independent', category: 'education', series: 'Trainingspläne', silent: true, audio: TRAINING,
    intro: { title: '4-Tage-Split', tag: 'Ober / Unter', vo: 'Die Grundübungen:' }, // the full plan (9 exercises) is the reply to PLAN (videos/de-tiktok/UPLOAD.md)
    hooks: ['Kein Plan im Gym? {y:Nimm den hier.}', 'Jeder Muskel {y:2× pro Woche}', 'Der Plan für {y:jeden}, der keinen hat'],
    pain: ['Gym · „Was mach ich heute?“', 'Notiz · Brust? Rücken? Beine?', 'Video · „Bester Plan 2026“ (37 min)', 'Gym · 20 Minuten am Handy', 'Notiz · Letzte Woche: ??'],
    chapters: [
      { heading: 'Tag 1 + 3', tag: 'Oberkörper', steps: [
        { vo: 'Oberkörper: Bankdrücken.', item: { kind: 'exercise', name: 'Bankdrücken', muscle: 'Brust', dose: '4 × 6–8' }, screen: { shot: 'trainee/ex-bankdruecken.png', focus: R.exFirst } },
        { vo: 'Dazu Rudern mit der Langhantel.', item: { kind: 'exercise', name: 'Vorgebeugtes Rudern', muscle: 'Rücken', dose: '4 × 8–10' }, screen: { shot: 'trainee/ex-rudern.png', focus: R.exFirst } },
        { vo: 'Und Schulterdrücken.', item: { kind: 'exercise', name: 'Schulterdrücken', muscle: 'Schultern', dose: '3 × 8–10' }, screen: { shot: 'trainee/ex-schulterdruecken.png', focus: R.exFirst } },
      ] },
      { heading: 'Tag 2 + 4', tag: 'Unterkörper', steps: [
        { vo: 'Unterkörper: Kniebeuge.', item: { kind: 'exercise', name: 'Kniebeuge', muscle: 'Beine', dose: '4 × 5–8' }, screen: { shot: 'trainee/ex-kniebeuge.png', focus: R.exKniebeuge } },
        { vo: 'Rumänisches Kreuzheben für die Rückseite.', item: { kind: 'exercise', name: 'Rumänisches Kreuzheben', muscle: 'Beinbeuger', dose: '3 × 8–10' }, screen: { shot: 'trainee/ex-rdl.png', focus: R.exFirst } },
        { vo: 'Montag, Dienstag, Donnerstag, Freitag.', callout: 'Mo · Di · Do · Fr' },
      ] },
    ],
    outro: { ask: 'Willst du den ganzen Plan?', keyword: 'Plan', sub: '', vo: 'Willst du den ganzen Plan?' },
    post: '4-Tage-Split Ober/Unter, die Grundübungen: Mo + Do Oberkörper (Bankdrücken 4×6–8, Rudern 4×8–10, Schulterdrücken 3×8–10), Di + Fr Unterkörper (Kniebeuge 4×5–8, Rumänisches Kreuzheben 3×8–10). Kommentier PLAN für den ganzen Plan. App: ForgeForm, Link in Bio. ' + SOLO,
  },
  {
    id: 'protein-snacks', lang: 'de', title: '5 Protein-Snacks unter 200 kcal', audience: 'independent', category: 'education', series: 'Protein', silent: true, audio: TEACHING,
    intro: { title: 'Protein-Snacks', tag: 'unter 200 kcal', vo: 'Stattdessen:' },
    hooks: ['5 Snacks mit {y:20 g Protein} und mehr', 'Du kommst nie auf {r:dein Protein}?', 'Satt, {y:20 g Protein}, unter 200 kcal'],
    pain: ['Snack · Schokoriegel', 'Snack · Chips', 'Snack · Croissant vom Bäcker', 'Snack · Müsliriegel', '„Ich komm nie auf mein Protein“'],
    chapters: [
      { heading: 'Aus dem Kühlregal', tag: 'Milch', steps: [
        { vo: 'Skyr, 200 g: 20 g Protein.', item: { kind: 'food', name: 'Skyr', grams: 200, kcal: 128, protein: 20.7, bls: 'M710100', says: '20 g Protein' }, screen: { shot: 'trainee/food-skyr.png', focus: R.protein2 } },
        { vo: 'Magerquark, 200 g: 24 g Protein.', item: { kind: 'food', name: 'Magerquark', grams: 200, kcal: 132, protein: 23.7, bls: 'M713100', says: '24 g Protein' }, screen: { shot: 'trainee/food-magerquark.png', focus: R.protein3 } },
        { vo: 'Körniger Frischkäse, 200 g: 24 g.', item: { kind: 'food', name: 'Körniger Frischkäse', grams: 200, kcal: 146, protein: 23.6, bls: 'M711100', says: '24 g Protein' }, screen: { shot: 'trainee/food-koerniger-frischkaese.png', focus: R.protein2 } },
      ] },
      { heading: 'Ohne Kühlschrank', tag: 'Dose + Tofu', steps: [
        { vo: 'Thunfisch im Saft, 120 g: 28 g.', item: { kind: 'food', name: 'Thunfisch im Saft', grams: 120, kcal: 114, protein: 27.4, bls: 'T121902', says: '28 g Protein' }, screen: { shot: 'trainee/food-thunfisch.png', focus: R.protein2 } },
        { vo: 'Tofu, 150 g: 24 g.', item: { kind: 'food', name: 'Tofu', grams: 150, kcal: 173, protein: 23.3, bls: 'H861000', says: '24 g Protein' }, screen: { shot: 'trainee/food-tofu.png', focus: R.protein1 } },
        { vo: 'Alle unter 200 Kalorien.', callout: 'Alle unter 200 kcal.' },
      ] },
    ],
    outro: { ask: 'Willst du die Einkaufsliste?', keyword: 'Liste', sub: '', vo: 'Willst du die Einkaufsliste?' },
    post: 'Fünf Snacks mit 20 g Protein und mehr, alle unter 200 kcal: Skyr, Magerquark, körniger Frischkäse (je 200 g), Thunfisch im eigenen Saft (120 g), Tofu (150 g). Werte aus dem Bundeslebensmittelschlüssel. Kommentier LISTE. App: ForgeForm, Link in Bio. #protein #highprotein ' + SOLO,
  },
  {
    id: 'protein-rechnung', lang: 'de', title: 'Wie viel Protein du brauchst', audience: 'independent', category: 'education', series: 'Protein', silent: true, audio: TEACHING,
    intro: { title: 'Protein', tag: 'deine Zahl', vo: 'Die Rechnung:' },
    hooks: ['Wie viel Protein brauchst du {y:wirklich}?', 'Nein, keine {r:2 g pro Kilo}', 'Deine Protein-Zahl in {y:10 Sekunden}'],
    pain: ['„2 g pro Kilo, mindestens!“', '„300 g am Tag!“', '„Ohne Shake kein Muskel!“', '„So viel du schaffst!“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Die Zahl', steps: [
        { vo: '1,6 g pro Kilo reichen: Meta-Analyse aus 49 Studien.', item: { kind: 'stat', value: '1,6 g', label: 'pro kg Körpergewicht' }, screen: { shot: 'trainee/progress.png', focus: R.progressCard } },
        { vo: 'Mal dein Gewicht: hier 84,6 kg.', item: { kind: 'stat', value: '84,6 kg', label: 'Körpergewicht' }, screen: { shot: 'trainee/weight.png', focus: R.weightChart } },
        { vo: 'Das sind rund 135 g am Tag.', line: '84,6 × 1,6 ≈ {y:135 g}' },
        { vo: 'Auf vier Mahlzeiten: je 34 g.', callout: '4 × 34 g' },
      ] },
    ],
    outro: { ask: 'Speicher dir das.', sub: '', vo: 'Speicher dir das.' },
    post: 'Etwa 1,6 g Protein pro kg Körpergewicht: darüber brachte mehr Protein in einer Meta-Analyse aus 49 Studien keinen zusätzlichen Muskelzuwachs (Morton et al., Br J Sports Med 2018). Bei 84,6 kg: rund 135 g am Tag, 4 × 34 g. App: ForgeForm, Link in Bio. #protein #muskelaufbau ' + SOLO,
  },
  {
    id: 'kalorien-fehler', lang: 'de', title: '3 Fehler beim Kalorienzählen', audience: 'independent', category: 'education', series: 'Kalorien', silent: true, audio: TEACHING,
    intro: { title: 'Kalorien zählen', tag: '3 Fehler', vo: 'Die 3 Fehler:' },
    hooks: ['Du zählst Kalorien und {r:nichts} passiert?', 'Darum klappt dein Kalorienzählen {r:nicht}', 'Fehler Nr. 3 macht {y:fast jeder}'],
    pain: ['„Ich ess doch kaum was“', 'Waage · seit 3 Wochen gleich', '„Das Öl zählt doch nicht“', '„Am Wochenende zähl ich nicht“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Fehler', steps: [
        { vo: 'Fehler 1: schätzen statt scannen.', item: { kind: 'screen', shot: 'trainee/scanned.png', focus: R.scannedCard } },
        { vo: 'Fehler 2: Kleinigkeiten. 30 g Mandeln haben 163 Kalorien.', item: { kind: 'food', name: 'Mandeln', grams: 30, kcal: 163, protein: 6.7, bls: 'H210100', says: '163 kcal' }, screen: { shot: 'trainee/food-mandeln.png', focus: R.protein1 } },
        { vo: 'Fehler 3: nur auf heute schauen.', item: { kind: 'screen', shot: 'trainee/progress.png', focus: R.progressCard } },
        { vo: 'Die Woche zählt, nicht der Tag.', callout: 'Die Woche zählt.' },
      ] },
    ],
    outro: { ask: 'Welcher war es bei dir?', keyword: '1, 2 oder 3', sub: '', vo: 'Welcher war es bei dir?' },
    post: 'Drei Fehler beim Kalorienzählen: schätzen statt scannen, Kleinigkeiten vergessen (30 g Mandeln = 163 kcal), nur auf den Tag statt auf die Woche schauen. App: ForgeForm, Link in Bio. #kalorienzählen #abnehmen ' + SOLO,
  },
  {
    id: 'progression', lang: 'de', title: 'So wirst du jede Woche stärker', audience: 'independent', category: 'education', series: 'Krafttraining', silent: true, audio: TRAINING,
    intro: { title: 'Stärker werden', tag: 'jede Woche', vo: 'Doppelte Progression:' },
    hooks: ['Seit Monaten {r:dasselbe} Gewicht?', 'So wirst du {y:jede Woche} stärker', 'Das Prinzip, das {y:alles} entscheidet'],
    pain: ['Bankdrücken · 80 kg × 8', 'Bankdrücken · 80 kg × 8', 'Bankdrücken · 80 kg × 8', 'Notiz · „Warum geht nichts vorwärts?“'],
    chapters: [
      { heading: 'Teil 1', tag: '3 Wochen', steps: [
        { vo: 'Woche 1: 80 kg, 8 Wiederholungen.', item: { kind: 'exercise', name: 'Bankdrücken', muscle: 'Woche 1', dose: '80 × 8' }, screen: { shot: 'trainee/ex-bankdruecken.png', focus: R.exFirst } },
        { vo: 'Woche 2: gleiches Gewicht, eine Wiederholung mehr.', item: { kind: 'exercise', name: 'Bankdrücken', muscle: 'Woche 2', dose: '80 × 9' }, screen: { shot: 'trainee/ex-bankdruecken.png', focus: R.exFirst } },
        { vo: 'Woche 3: 2,5 kg mehr, zurück auf 8.', item: { kind: 'exercise', name: 'Bankdrücken', muscle: 'Woche 3', dose: '82,5 × 8' }, screen: { shot: 'trainee/workout.png', focus: R.workoutCard } },
        { vo: 'Erst Wiederholungen, dann Gewicht.', callout: 'Erst Wdh., dann Gewicht.' },
      ] },
    ],
    outro: { ask: 'Schick das deinem Trainingspartner.', sub: '', vo: 'Schick das deinem Trainingspartner.' },
    post: 'Doppelte Progression: gleiches Gewicht, bis du eine Wiederholung mehr schaffst, dann 2,5 kg drauf und zurück auf die untere Wiederholungszahl. ForgeForm zeigt dir über jedem Satz, was du letztes Mal geschafft hast. Link in Bio. #krafttraining #progressiveoverload ' + SOLO,
  },
  // ───────────── Added 1 Dec 2026 from reports/Next shorts for TikTok.md ─────────────
  {
    id: 'fotos-galerie', lang: 'de', title: 'Fortschrittsfotos in der Galerie', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Fortschrittsfotos', tag: 'an einem Ort', vo: 'Oder so:' },
    hooks: ['Wo liegen die Fotos deiner Kunden? {r:In deiner Galerie?}', 'Fortschrittsfotos {r:im Chat}?', '„Schick mir nochmal das Foto {r:vom Oktober}“'],
    pain: ['Chat · Foto von Sophie', 'Galerie · 2.418 Fotos', '„Schick mir nochmal das Foto vom Oktober“', 'Ordner · Kunden_Fotos_final_2'],
    chapters: [
      // Stock photos without people (capture/stock/SOURCES.md); never claim the photos are encrypted (only chat is).
      { heading: 'Teil 1', tag: 'Fotos', steps: [
        { vo: 'Dein Kunde macht das Foto in der App.', item: { kind: 'screen', shot: 'client/photos.png', focus: R.clientPhotos } },
        { vo: 'Du siehst es bei ihm, mit Datum.', item: { kind: 'screen', shot: 'console-mobile/client-sophie-photos.png', focus: M.photos } },
        { vo: 'Nicht in deiner Galerie.', callout: 'Nicht in deiner Galerie.' },
      ] },
    ],
    outro: { ask: 'Wo landen die Fotos deiner Kunden?', sub: '', vo: 'Wo landen die Fotos deiner Kunden?' },
    post: 'Fortschrittsfotos deiner Kunden im Chat und in deiner Handy-Galerie? In ForgeForm macht dein Kunde das Foto in der App, und du siehst es in der Trainer-Konsole bei ihm, mit Datum. Link in Bio. ' + COACH,
  },
  {
    id: 'demo-videos', lang: 'de', title: 'Demo-Videos für Übungen', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Demo-Videos', tag: 'deine eigenen', vo: 'Oder so:' },
    hooks: ['„Wie ging nochmal Kreuzheben?“ {r:Zum 20. Mal}', 'Die gleiche Technikfrage, {r:jede Woche}?', 'Erklär die Übung {y:einmal}'],
    pain: ['Chat · „Wie ging nochmal RDL?“', 'Chat · „Ist das so richtig?“ (Video)', 'Link · Video, 14:32 min', 'Sprachnachricht · 3 min'],
    chapters: [
      // Stock clip with the face out of frame (capture/stock/SOURCES.md). Demo videos need a paid trainer plan: said on screen and in the post.
      { heading: 'Teil 1', tag: 'Demo-Video', steps: [
        // The coach's own upload first (the owner: it looked like videos the app ships): empty editor, then the card, then the video.
        { vo: 'Du lädst dein eigenes Video hoch.', item: { kind: 'screen', shot: 'console-mobile/demo-empty.png', focus: M.demoEmpty } },
        { vo: 'Es hängt direkt an der Übung.', item: { kind: 'screen', shot: 'console-mobile/demo-button.png', focus: M.demoCard } },
        { vo: 'Deine Kunden sehen dein Video bei dieser Übung.', note: 'In den bezahlten Trainer-Tarifen', item: { kind: 'screen', shot: 'console-mobile/demo-editor.png', focus: M.demoVideo } },
        { vo: 'Einmal erklären. Für alle.', callout: 'Einmal erklären. Für alle.' },
      ] },
    ],
    outro: { ask: 'Welche Übung erklärst du am häufigsten?', sub: '', vo: 'Welche Übung erklärst du am häufigsten?' },
    post: 'Die gleiche Technikfrage zum zwanzigsten Mal? In der ForgeForm Trainer-Konsole nimmst du die Übung einmal selbst auf und lädst dein Video an der Übung hoch; deine Kunden sehen es, wenn sie diese Übung trainieren. In den bezahlten Trainer-Tarifen. Link in Bio. ' + COACH,
  },
  {
    id: 'hybrid-blindflug', lang: 'de', title: 'Hybrid-Coaching: die anderen 6 Tage', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Hybrid-Coaching', tag: 'die anderen 6 Tage', vo: 'Oder so:' },
    hooks: ['Du siehst sie {y:dienstags}. Und Mittwoch bis Montag?', 'Hybrid-Coaching: {r:6 Tage} blind?', 'Was macht dein Kunde, wenn du {r:nicht} da bist?'],
    pain: ['Dienstag · Termin im Studio', 'Mittwoch · ?', 'Freitag · ?', 'Samstag · „Training war okay“', 'Montag · „Hab’s nicht geschafft“'],
    chapters: [
      // Captures from the 30 Nov set (frozen to 28 Nov) that no reel had used; the Volumen/Ø RPE tiles read "—" and stay out of frame.
      { heading: 'Teil 1', tag: 'Zwischen den Terminen', steps: [
        { vo: 'Jede Einheit, die dein Kunde allein trainiert.', item: { kind: 'screen', shot: 'console-mobile/session-review.png', focus: M.rvSessions } },
        { vo: 'Satz für Satz, mit RPE.', item: { kind: 'screen', shot: 'console-mobile/session-review.png', focus: M.rvSets } },
        { vo: 'Wer abrutscht, siehst du sofort.', item: { kind: 'screen', shot: 'console-mobile/client-sophie-2.png', focus: M.rosterTom } },
        { vo: 'Du siehst auch die anderen sechs Tage.', callout: 'Auch Mittwoch bis Montag.' },
      ] },
    ],
    outro: { ask: 'Wie viele Tage siehst du deine Kunden?', sub: '', vo: 'Wie viele Tage siehst du deine Kunden?' },
    post: 'Hybrid-Coaching: einmal die Woche im Studio, sechs Tage dazwischen. In der ForgeForm Trainer-Konsole siehst du jede Einheit, die dein Kunde allein trainiert, Satz für Satz mit RPE, und wer abrutscht, steht im Dashboard. Link in Bio. ' + COACH,
  },
  {
    id: 'checkin-fragen', lang: 'de', title: 'Eigene Check-in-Fragen', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true, audio: FOR_COACHES,
    intro: { title: 'Check-in', tag: 'deine Fragen', vo: 'Frag, was du wissen willst:' },
    hooks: ['Du willst wissen, wie’s dem {r:Knie} geht?', 'Dein Check-in fragt nur {r:„Energie 1–5“}?', 'Frag deine Kunden, was {y:du} wissen willst'],
    pain: ['Check-in · „Energie 3/5“', 'WhatsApp · „Wie geht’s dem Knie?“', 'Formular · gleiche Fragen für alle', 'Notiz · „Knie nachfragen!“'],
    chapters: [
      // Questions seeded by seed-trainer.mjs; the client screens are Tom (not checked in yet) and Sophie (answered).
      { heading: 'Teil 1', tag: 'Deine Fragen', steps: [
        { vo: 'Deine eigenen Fragen, einmal angelegt.', item: { kind: 'screen', shot: 'console-mobile/checkin-questions.png', focus: M.ciKnee } },
      ] },
      { heading: 'Teil 2', tag: 'Beim Kunden', steps: [
        { vo: 'Dein Kunde sieht seine Woche schon ausgefüllt.', item: { kind: 'screen', shot: 'client-tom/checkin-form.png', focus: R.formWeek } },
        { vo: 'Darunter stehen deine Fragen.', item: { kind: 'screen', shot: 'client-tom/checkin-form.png', focus: R.formQuestions } },
        { vo: 'Die Antworten landen bei dir.', item: { kind: 'screen', shot: 'console-mobile/client-sophie-answers.png', focus: M.ciAnswers } },
        { vo: 'Du fragst, was du wissen willst.', callout: 'Deine Fragen. Jede Woche.' },
      ] },
    ],
    outro: { ask: 'Welche Frage stellst du jeden Check-in?', sub: '', vo: 'Welche Frage stellst du jeden Check-in?' },
    post: 'Eigene Fragen im Check-in: In der ForgeForm Trainer-Konsole legst du deine Fragen einmal an (Bewertung 1–5, Ja/Nein oder Text), für alle oder pro Kunde. Dein Kunde sieht seine Woche schon ausgefüllt und beantwortet darunter deine Fragen. Link in Bio. ' + COACH,
  },
  {
    id: 'weihnachtsmarkt', lang: 'de', title: 'Weihnachtsmarkt-Check', audience: 'independent', category: 'education', series: 'Kalorien', silent: true, audio: TEACHING,
    intro: { title: 'Weihnachtsmarkt', tag: 'Kalorien-Check', vo: 'Der Check:' },
    hooks: ['Glühwein, Bratwurst, Langos: {y:Was hat am meisten?}', 'Rate mal: {r:Glühwein} oder {r:Bratwurst}?', 'Der {y:Weihnachtsmarkt} in Kalorien'],
    pain: ['„Nur ein Glühwein“', '„Die Bratwurst zählt doch nicht“', 'Weihnachtsfeier · Freitag', 'Weihnachtsmarkt · Samstag', '„Ab Januar zähl ich wieder“'],
    chapters: [
      // Values are the app's BLS 4.0 entries for the portion shown on screen; press figures for Glühwein disagree, so none is used.
      { heading: 'Teil 1', tag: 'Trinken', steps: [
        { vo: 'Glühwein, 0,2 l: 192 kcal.', item: { kind: 'food', name: 'Glühwein', grams: 200, kcal: 192, protein: 0.5, bls: 'P281000', says: '192 kcal' }, screen: { shot: 'trainee/food-gluehwein.png', focus: R.kcal1 } },
        { vo: 'Eierpunsch, 0,2 l: 340 kcal.', item: { kind: 'food', name: 'Eierpunsch', grams: 200, kcal: 340, protein: 6.4, bls: 'P8A3000', says: '340 kcal' }, screen: { shot: 'trainee/food-eierpunsch.png', focus: R.kcal1 } },
      ] },
      { heading: 'Teil 2', tag: 'Essen', steps: [
        { vo: 'Rostbratwurst ohne Brötchen: 178 kcal.', item: { kind: 'food', name: 'Rostbratwurst', grams: 100, kcal: 178, protein: 15.9, bls: 'W222600', says: '178 kcal' }, screen: { shot: 'trainee/food-rostbratwurst.png', focus: R.kcal1 } },
        { vo: 'Gebratene Maronen, 100 g: 228 kcal.', item: { kind: 'food', name: 'Maronen, gebraten', grams: 100, kcal: 228, protein: 3, bls: 'H230182', says: '228 kcal' }, screen: { shot: 'trainee/food-maronen.png', focus: R.kcal3 } },
        { vo: 'Langos, 150 g: 510 kcal.', item: { kind: 'food', name: 'Langos', grams: 150, kcal: 510, protein: 12.9, bls: 'D7A6700', says: '510 kcal' }, screen: { shot: 'trainee/food-langos.png', focus: R.kcal2 } },
        { vo: 'Der Eierpunsch hat fast doppelt so viel wie die Bratwurst.', callout: 'Eierpunsch: fast 2 × Bratwurst.' },
      ] },
    ],
    outro: { ask: 'Was hättest du geschätzt?', sub: '', vo: 'Was hättest du geschätzt?' },
    post: 'Weihnachtsmarkt in Kalorien, pro Portion: Glühwein 0,2 l 192 kcal, Eierpunsch 0,2 l 340 kcal, Rostbratwurst 100 g (ohne Brötchen) 178 kcal, gebratene Maronen 100 g 228 kcal, Langos 150 g 510 kcal. Werte aus dem Bundeslebensmittelschlüssel (BLS 4.0). App: ForgeForm, Link in Bio. #weihnachtsmarkt #kalorien ' + SOLO,
  },
  {
    id: 'wursttheke', lang: 'de', title: 'Supermarkt-Check: Wursttheke', audience: 'independent', category: 'education', series: 'Supermarkt-Check', silent: true, audio: TEACHING,
    intro: { title: 'Wursttheke', tag: '50 g aufs Brot', vo: 'Der Check:' },
    hooks: ['Salami oder Putenbrust: {y:gleich viel Protein}?', 'Was du aufs Brot legst, {r:zählt mit}', 'Wursttheke: {y:4 Sorten} im Check'],
    pain: ['Brotzeit · 2 Scheiben Salami', '„Wurst ist doch Protein“', 'Pausenbrot · jeden Tag', '„Der Belag zählt nicht“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Gleich viel Protein', steps: [
        { vo: 'Putenbrust, 50 g: 54 kcal.', item: { kind: 'food', name: 'Putenbrust', grams: 50, kcal: 54, protein: 11.5, bls: 'W561000', says: '54 kcal' }, screen: { shot: 'trainee/food-putenbrust.png', focus: R.kcal3 } },
        { vo: 'Kochschinken, 50 g: 65 kcal.', item: { kind: 'food', name: 'Kochschinken', grams: 50, kcal: 65, protein: 11.3, bls: 'W424000', says: '65 kcal' }, screen: { shot: 'trainee/food-kochschinken.png', focus: R.kcal2 } },
        { vo: 'Salami, 50 g: 187 kcal.', item: { kind: 'food', name: 'Salami', grams: 50, kcal: 187, protein: 11.8, bls: 'W140000', says: '187 kcal' }, screen: { shot: 'trainee/food-salami.png', focus: R.kcal1 } },
      ] },
      { heading: 'Teil 2', tag: 'Der Rest', steps: [
        { vo: 'Leberwurst, 50 g: 179 kcal, halb so viel Protein.', item: { kind: 'food', name: 'Leberwurst', grams: 50, kcal: 179, protein: 6.2, bls: 'W310000', says: '179 kcal' }, screen: { shot: 'trainee/food-leberwurst.png', focus: R.kcal3 } },
        { vo: 'Gleiches Protein, mehr als dreimal so viele Kalorien.', callout: 'Gleiches Protein. 3 × die Kalorien.' },
      ] },
    ],
    outro: { ask: 'Was liegt bei dir aufs Brot?', sub: '', vo: 'Was liegt bei dir aufs Brot?' },
    post: 'Wursttheke, je 50 g: Putenbrust 54 kcal und 11,5 g Protein, Kochschinken 65 kcal und 11,3 g, Salami 187 kcal und 11,8 g, Leberwurst 179 kcal und 6,2 g. Werte aus dem Bundeslebensmittelschlüssel (BLS 4.0). App: ForgeForm, Link in Bio. #supermarktcheck #protein ' + SOLO,
  },
];
