import { M, R } from '../regions';
import type { InfoReel } from './types';

// German info reels: information first, the app as one item among the content.
// Food values are BLS per-100 g figures from the app's own list (fittnes_tracker/assets/data/
// verified_foods_de.json), scaled to the portion; qa.mjs recomputes them from that file.
// App screens show the seeded demo accounts and say so. Opinions are worded as opinions.
const SOLO = '#fitness #krafttraining #gym #ernährung #fitnesstipps';
const COACH = '#personaltrainer #onlinecoaching #fitnesscoach #coaching';

/** The same console in a browser window: the closing chapter of every coach reel. */
const desk = (shot: string, focus: (typeof R)[keyof typeof R]) => ({
  heading: 'Auch am Rechner', tag: 'Auch im Browser',
  steps: [{ vo: 'Die Trainer-Konsole läuft auch im Browser am Rechner, mit denselben Daten wie am Handy.', item: { kind: 'screen' as const, shot: `console-desktop/${shot}.png`, focus } }],
});

export const REELS_DE: InfoReel[] = [
  // ───────────── For coaches: problem first, no narrator (§13) ─────────────
  {
    id: 'sonntag-checkins', lang: 'de', title: 'Sonntag, 17 Check-ins', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true,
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
    id: 'chats-tabellen', lang: 'de', title: 'Coaching in fünf Apps', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true,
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
    id: 'stille-kuendigung', lang: 'de', title: 'Kunden, die leise gehen', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true,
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
    id: 'onboarding-schnell', lang: 'de', title: 'Onboarding ohne PDF', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true,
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
  // ───────────── For coaches (first) ─────────────
  {
    id: 'konsole-funktionen', lang: 'de', title: 'Die Trainer-Konsole in 6 Funktionen', audience: 'trainers', category: 'product', series: 'Für Coaches',
    intro: { title: 'Trainer-Konsole', tag: '6 Funktionen', vo: 'Die Trainer-Konsole von ForgeForm in sechs Funktionen.' },
    hooks: ['Alle Kunden auf {y:einem} Bildschirm', '6 Funktionen für {y:Online-Coaches}', 'Was die Konsole dir {y:abnimmt}'],
    chapters: [
      { heading: 'Funktion 1', tag: 'Kundenübersicht', steps: [
        { vo: 'Eins: alle Kunden auf einen Blick, mit Trainingstreue und letztem Training.', item: { kind: 'screen', shot: 'console-mobile/dashboard.png', focus: M.roster } },
        { vo: 'Wer nachlässt, fällt sofort auf.', line: 'Wer {r:nachlässt}, fällt auf' },
      ] },
      { heading: 'Funktion 2', tag: 'Check-ins', steps: [
        { vo: 'Zwei: Wochen-Check-ins, in denen die Zahlen schon ausgefüllt sind.', item: { kind: 'screen', shot: 'console-mobile/check-ins.png', focus: M.inbox } },
        { vo: 'Einheiten, Kalorien, Tage im Ziel und Gewicht kommen direkt aus dem Log.', item: { kind: 'screen', shot: 'console-mobile/client-sophie.png', focus: M.checkinStats } },
      ] },
      { heading: 'Funktion 3', tag: 'Ernährungsziele', steps: [
        { vo: 'Drei: Kalorien- und Makroziele setzen, auf Wunsch getrennt für Ruhetage.', item: { kind: 'screen', shot: 'console-mobile/nutrition.png', focus: M.targets } },
      ] },
      { heading: 'Funktion 4', tag: 'Trainingsrückblick', steps: [
        { vo: 'Vier: jeder geloggte Satz, mit Gewicht, Wiederholungen und RPE.', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sets } },
      ] },
      { heading: 'Funktion 5', tag: 'Programme', steps: [
        { vo: 'Fünf: ein Programm einmal bauen und jedem Kunden eine eigene Kopie zuweisen.', item: { kind: 'screen', shot: 'console-mobile/programmes.png', focus: M.programme } },
      ] },
      { heading: 'Funktion 6', tag: 'Einladen', steps: [
        { vo: 'Sechs: Kunden per Link einladen. Sie treten in ihrer eigenen App bei.', item: { kind: 'screen', shot: 'console-mobile/invite.png', focus: M.inviteSheet } },
      ] },
      desk('dashboard', R.roster),
    ],
    outro: { ask: 'Welche Funktion fehlt dir noch?', sub: '', vo: 'Welche Funktion fehlt dir noch? Schreib es in die Kommentare.' },
    post: 'Die ForgeForm Trainer-Konsole: Kundenübersicht mit Trainingstreue, Wochen-Check-ins mit ausgefüllten Zahlen, Kalorien- und Makroziele (auch getrennt für Ruhetage), jeder geloggte Satz mit RPE, Programmbibliothek und Einladung per Link. Am Handy und im Browser. Link in Bio. ' + COACH,
  },
  {
    id: 'checkin-vorlage', lang: 'de', title: 'Wochen-Check-in für Coaches', audience: 'trainers', category: 'education', series: 'Für Coaches',
    intro: { title: 'Wochen-Check-in', tag: 'für Coaches', vo: 'Coaches: so sieht ein Wochen-Check-in aus, der in einer Minute erledigt ist.',
      items: [{ kind: 'stat', value: '1–5', label: 'Energie' }, { kind: 'stat', value: '4/4', label: 'Einheiten' }, { kind: 'stat', value: '1–5', label: 'Schlaf' }] },
    hooks: ['3 Fragen + {y:4 Zahlen}. Mehr braucht es nicht.', 'Der Check-in in {y:einer Minute}', 'Was du {r:nicht} mehr abfragen musst'],
    chapters: [
      { heading: 'Teil 1', tag: 'Die Fragen', steps: [
        { vo: 'Drei Fragen an den Kunden. Energie, von eins bis fünf.', item: { kind: 'stat', value: '1–5', label: 'Energie' }, screen: { shot: 'console-mobile/client-sophie.png', focus: M.answers } },
        { vo: 'Schlaf, auch eins bis fünf.', item: { kind: 'stat', value: '1–5', label: 'Schlaf' } },
        { vo: 'Und eine offene Frage: Was war los diese Woche?', item: { kind: 'stat', value: '?', label: 'Notiz' } },
        { vo: 'Jede Woche gleich, damit man sie vergleichen kann.', line: 'Jede Woche {y:gleich}' },
      ] },
      { heading: 'Teil 2', tag: 'Die Zahlen', steps: [
        { vo: 'Die Zahlen fragst du nicht ab. Die kommen aus dem, was geloggt wurde.', line: '{r:Nicht abfragen}, {g:aus dem Log}' },
        { vo: 'Einheiten, Kalorienschnitt, Tage im Proteinziel, Gewicht zur Vorwoche: alles schon drin.', item: { kind: 'screen', shot: 'console-mobile/client-sophie.png', focus: M.checkinStats } },
        { vo: 'Vier von vier Einheiten, sieben von sieben Tagen im Ziel.', line: '{y:4 von 4} Einheiten · {y:7 von 7} Tage' },
      ] },
      { heading: 'Teil 3', tag: 'Der Ablauf', steps: [
        { vo: 'Am Sonntag: lesen, antworten, als geprüft markieren.', item: { kind: 'screen', shot: 'console-mobile/check-ins.png', focus: M.inbox } },
        { vo: 'Eine Minute pro Kunde.', callout: '{y:1 Minute} pro Kunde' },
      ] },
      desk('client-sophie', R.checkinStats),
    ],
    outro: { ask: 'Coaches, wollt ihr die Vorlage?', keyword: 'Check-in', sub: 'Teil 2: {y:Warnsignale}', vo: 'Coaches, wollt ihr die Vorlage? Kommentiert Check-in.' },
    post: 'Wochen-Check-in: drei Fragen (Energie, Schlaf, Notiz) plus vier Zahlen aus dem Log (Einheiten, Kalorienschnitt, Tage im Ziel, Gewichtstrend). In der ForgeForm Trainer-Konsole kommen die Zahlen schon ausgefüllt an. Kommentiere CHECK-IN für die Vorlage. Link in Bio. ' + COACH,
  },
  {
    id: 'warnsignale', lang: 'de', title: '3 Warnsignale, dass ein Kunde abspringt', audience: 'trainers', category: 'education', series: 'Für Coaches',
    intro: { title: 'Kunde springt ab?', tag: '3 Warnsignale', vo: 'Drei Warnsignale, dass ein Kunde bald abspringt.',
      items: [{ kind: 'stat', value: '34 %', label: 'Trainingstreue' }, { kind: 'stat', value: '–', label: 'Check-in' }, { kind: 'stat', value: '3/14', label: 'Tage geloggt' }] },
    hooks: ['Erkenn es, {y:bevor} er kündigt', 'Diese Kunden {r:kündigen} als Nächstes', 'Woran du es {y:vorher} siehst'],
    chapters: [
      { heading: 'Signal #1', tag: 'Trainingstreue', steps: [
        { vo: 'Signal eins: die Trainingstreue fällt. Hier vierunddreißig Prozent in den letzten vier Wochen.', item: { kind: 'screen', shot: 'console-mobile/client-tom.png', focus: M.tomAdherence } },
        { vo: 'Wenn das zwei Wochen so bleibt, ist es kein Ausrutscher mehr.', line: '{r:Unter 50 %}, zwei Wochen lang' },
      ] },
      { heading: 'Signal #2', tag: 'Check-in', steps: [
        { vo: 'Signal zwei: der Check-in bleibt aus.', item: { kind: 'screen', shot: 'console-mobile/client-tom.png', focus: M.tomWaiting } },
        { vo: 'Keine Antwort ist auch eine Antwort.', line: '{r:Kein Check-in}, keine Antwort' },
      ] },
      { heading: 'Signal #3', tag: 'Essen', steps: [
        { vo: 'Signal drei: das Essen wird nicht mehr geloggt. Zum Beispiel drei von vierzehn Tagen.', item: { kind: 'stat', value: '3/14', label: 'Tage geloggt' }, screen: { shot: 'console-mobile/dashboard.png', focus: M.roster } },
        { vo: 'Dann nicht warten. Heute anschreiben.', callout: 'Heute {y:anschreiben}' },
      ] },
      desk('dashboard', R.tomTile),
    ],
    outro: { ask: 'Welches Signal übersiehst du am ehesten?', keyword: '1, 2 oder 3', sub: 'Teil 2: {y:die Nachricht}, die du dann schickst', vo: 'Welches Signal übersiehst du am ehesten? Eins, zwei oder drei?' },
    post: 'Drei Warnsignale: Trainingstreue unter 50 % über zwei Wochen, kein Check-in, Essen nicht mehr geloggt. In der ForgeForm Trainer-Konsole siehst du alle drei auf einem Bildschirm. Link in Bio. ' + COACH,
  },
  {
    id: 'onboarding', lang: 'de', title: 'Neuen Kunden onboarden in 4 Schritten', audience: 'trainers', category: 'education', series: 'Für Coaches',
    intro: { title: 'Onboarding', tag: 'Online-Coaching', vo: 'So onboardest du einen neuen Online-Kunden in vier Schritten.',
      items: [{ kind: 'stat', value: '1', label: 'Einladen' }, { kind: 'stat', value: '2', label: 'Ziele setzen' }, { kind: 'stat', value: '3', label: 'Plan zuweisen' }, { kind: 'stat', value: '4', label: 'Check-in-Tag' }] },
    hooks: ['Neuer Kunde? {y:4 Schritte}, dann läuft es.', 'Onboarding ohne {r:PDF} und Tabelle', 'Was du am {y:ersten Tag} einrichtest'],
    chapters: [
      { heading: 'Schritt 1', tag: 'Einladen', steps: [
        { vo: 'Schritt eins: einladen. Du schickst einen Link oder einen Code, und der Kunde tritt in seiner App bei.', item: { kind: 'screen', shot: 'console-mobile/invite.png', focus: M.inviteSheet } },
        { vo: 'Kein Formular, keine Tabelle.', line: 'Ein {y:Link}. Kein Formular-Chaos.' },
      ] },
      { heading: 'Schritt 2', tag: 'Ziele', steps: [
        { vo: 'Schritt zwei: die Ziele. Kalorien und Makros, auf Wunsch getrennt für Ruhetage.', item: { kind: 'screen', shot: 'console-mobile/nutrition.png', focus: M.targets } },
        { vo: 'Zum Beispiel achtzehnhundertfünfzig an Trainingstagen und sechzehnhundert an Ruhetagen.', line: 'Training {y:1.850}, Ruhetag {y:1.600} kcal' },
      ] },
      { heading: 'Schritt 3', tag: 'Plan', steps: [
        { vo: 'Schritt drei: den Plan zuweisen. Aus deiner Bibliothek, als eigene Kopie für diesen Kunden.', item: { kind: 'screen', shot: 'console-mobile/programmes.png', focus: M.programme } },
        { vo: 'Die Kopie kannst du für ihn anpassen.', line: 'Eigene {y:Kopie}, frei anpassbar' },
      ] },
      { heading: 'Schritt 4', tag: 'Check-in-Tag', steps: [
        { vo: 'Schritt vier: den Check-in-Tag festlegen.', item: { kind: 'stat', value: 'Sa', label: 'Check-in-Tag' }, screen: { shot: 'console-mobile/client-sophie.png', focus: M.checkinStats } },
        { vo: 'Ab dann kommt jede Woche ein Check-in, in dem die Zahlen schon drinstehen.', line: 'Jede Woche, {g:Zahlen schon drin}' },
        { vo: 'Fertig. Vier Schritte.', callout: 'Fertig in 4 Schritten' },
      ] },
      desk('invite', R.inviteCard),
    ],
    outro: { ask: 'Was vergisst du beim Onboarding am ehesten?', sub: 'Teil 2: der {y:erste Check-in}', vo: 'Was vergisst du beim Onboarding am ehesten? Schreib es in die Kommentare.' },
    post: 'Neuen Online-Kunden onboarden: 1. einladen (Link oder Code), 2. Kalorien- und Makroziele setzen, auf Wunsch getrennt für Ruhetage, 3. Plan aus der Bibliothek zuweisen, 4. Check-in-Tag festlegen. So in der ForgeForm Trainer-Konsole. Link in Bio. ' + COACH,
  },
  {
    id: 'ruhetag-ziele', lang: 'de', title: 'Kalorienziele für Trainings- und Ruhetage', audience: 'trainers', category: 'education', series: 'Für Coaches',
    intro: { title: 'Ruhetag-Kalorien', tag: 'Für Coaches', vo: 'Gleiche Kalorien an Ruhetagen? So setzt du zwei Ziele.',
      items: [{ kind: 'stat', value: '1.850', label: 'Trainingstag' }, { kind: 'stat', value: '1.600', label: 'Ruhetag' }] },
    hooks: ['Ein Kalorienziel oder {y:zwei}?', 'Ruhetag heißt {r:weniger} essen?', 'Was an Ruhetagen {y:gleich} bleibt'],
    chapters: [
      { heading: 'Teil 1', tag: 'Die Idee', steps: [
        { vo: 'Die Idee: an Trainingstagen etwas mehr Energie.', line: 'Trainingstag: {y:mehr} Energie', screen: { shot: 'console-mobile/nutrition.png', focus: M.ring } },
        { vo: 'An Ruhetagen etwas weniger.', line: 'Ruhetag: {g:etwas weniger}' },
        { vo: 'Das ist eine Option, keine Pflicht. Am Ende zählt der Wochenschnitt.', note: 'Eine Option, keine Pflicht: der Wochenschnitt zählt.' },
      ] },
      { heading: 'Teil 2', tag: 'Das Beispiel', steps: [
        { vo: 'Ein Beispiel: vier Trainingstage mit achtzehnhundertfünfzig Kalorien.', item: { kind: 'stat', value: '1.850', label: 'Trainingstag · 4 pro Woche' }, screen: { shot: 'console-mobile/nutrition.png', focus: M.targets } },
        { vo: 'Drei Ruhetage mit sechzehnhundert.', item: { kind: 'stat', value: '1.600', label: 'Ruhetag · 3 pro Woche' } },
        { vo: 'Im Schnitt sind das etwa siebzehnhundertdreiundvierzig am Tag.', line: 'Schnitt: {y:≈ 1.743 kcal} am Tag' },
      ] },
      { heading: 'Teil 3', tag: 'Was gleich bleibt', steps: [
        { vo: 'Das Protein bleibt an beiden Tagen gleich.', item: { kind: 'stat', value: '130 g', label: 'Protein an beiden Tagen' }, screen: { shot: 'console-mobile/nutrition.png', focus: M.targets } },
        { vo: 'Was sich bewegt, sind vor allem die Kohlenhydrate.', item: { kind: 'stat', value: '208 / 152 g', label: 'Kohlenhydrate Training / Ruhe' } },
        { vo: 'Protein bleibt, Kohlenhydrate wandern.', callout: 'Protein bleibt' },
      ] },
      { heading: 'In der App', tag: 'Trainer-Konsole', steps: [
        { vo: 'In der Trainer-Konsole setzt du beide Ziele, und die App des Kunden nimmt automatisch das Ziel des Tages.', item: { kind: 'screen', shot: 'console-mobile/nutrition.png', focus: M.targets } },
      ] },
      desk('nutrition', R.targets),
    ],
    outro: { ask: 'Ein Ziel oder zwei: wie macht ihr das?', sub: 'Teil 2: {y:Makros} verteilen', vo: 'Und ihr: ein Ziel oder zwei? Schreibt es in die Kommentare.' },
    post: 'Getrennte Kalorienziele für Trainings- und Ruhetage: z. B. 4 × 1.850 kcal und 3 × 1.600 kcal ergeben im Schnitt ≈ 1.743 kcal am Tag. Protein bleibt gleich, die Kohlenhydrate wandern. In der ForgeForm Trainer-Konsole setzt du beide Ziele. Link in Bio. ' + COACH,
  },
  {
    id: 'programm-bibliothek', lang: 'de', title: 'Ein Programm für viele Kunden', audience: 'trainers', category: 'education', series: 'Für Coaches',
    intro: { title: 'Programme', tag: 'Für Coaches', vo: 'Ein Programm für zehn Kunden, ohne zehn Tabellen.',
      items: [{ kind: 'stat', value: '1 ×', label: 'bauen' }, { kind: 'stat', value: '10 ×', label: 'zuweisen' }] },
    hooks: ['Einmal bauen, {y:allen} zuweisen', 'Noch {r:12 Tabellen} für ein Programm?', 'So skaliert dein {y:Coaching}'],
    chapters: [
      { heading: 'Schritt 1', tag: 'Einmal bauen', steps: [
        { vo: 'Schritt eins: das Programm einmal bauen. Tag eins: Bankdrücken, vier Sätze, die erste Wiederholung pausiert.', item: { kind: 'exercise', name: 'Bankdrücken mit Langhantel', muscle: 'Erste Wdh. pausieren', dose: '5-5-5-8' }, screen: { shot: 'console-mobile/programmes.png', focus: M.programme } },
        { vo: 'Brustgestütztes Rudern, drei mal acht bis zehn.', item: { kind: 'exercise', name: 'Brustgestütztes Rudern', muscle: 'Rücken', dose: '3 × 8–10' } },
        { vo: 'Tag zwei: Kniebeuge und rumänisches Kreuzheben.', item: { kind: 'exercise', name: 'Kniebeuge', muscle: 'Beine', dose: '3 × 5' } },
        { vo: 'Gespeichert in deiner Bibliothek.', item: { kind: 'exercise', name: 'Rumän. Kreuzheben', muscle: 'Beinbeuger', dose: '3 × 8' } },
      ] },
      { heading: 'Schritt 2', tag: 'Zuweisen', steps: [
        { vo: 'Schritt zwei: aus der Bibliothek den Kunden zuweisen.', item: { kind: 'screen', shot: 'console-mobile/programmes.png', focus: M.programme } },
        { vo: 'Jeder Kunde bekommt seine eigene Kopie.', line: 'Jeder Kunde: {y:eigene Kopie}' },
      ] },
      { heading: 'Schritt 3', tag: 'Anpassen', steps: [
        { vo: 'Schritt drei: anpassen. Du änderst die Kopie für einen Kunden, und das Original und alle anderen bleiben, wie sie sind.', line: 'Kopie ändern, {g:Original bleibt}', screen: { shot: 'console-mobile/programmes.png', focus: M.programme } },
        { vo: 'Ein Programm, zehn Kunden.', callout: '1 Programm · 10 Kunden' },
      ] },
      desk('programmes', R.assignButton),
    ],
    outro: { ask: 'Wie viele Grundprogramme nutzt du für alle Kunden?', sub: 'Teil 2: {y:Fortschritt} prüfen', vo: 'Wie viele Grundprogramme nutzt du für alle deine Kunden?' },
    post: 'Ein Programm einmal bauen, beliebig vielen Kunden zuweisen: Jeder bekommt eine eigene Kopie, die du anpassen kannst, ohne das Original zu ändern. ForgeForm Trainer-Konsole, Link in Bio. ' + COACH,
  },
  {
    id: 'trainingsrueckblick', lang: 'de', title: 'Worauf du im Trainingsrückblick achtest', audience: 'trainers', category: 'education', series: 'Für Coaches',
    intro: { title: 'Trainings-Review', tag: 'Für Coaches', vo: 'Drei Dinge, auf die du im Trainingsrückblick deiner Kunden achten solltest.',
      items: [{ kind: 'stat', value: '1', label: 'Erledigt?' }, { kind: 'stat', value: '2', label: 'Gewicht und Wiederholungen' }, { kind: 'stat', value: '3', label: 'RPE' }] },
    hooks: ['3 Dinge, die du {y:jede Woche} prüfst', '„Hab trainiert“ reicht {r:nicht}', 'So liest du die {y:Sätze} deiner Kunden'],
    chapters: [
      { heading: 'Punkt 1', tag: 'Erledigt?', steps: [
        { vo: 'Punkt eins: wurde trainiert? Gemacht, übersprungen oder verpasst.', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sessions } },
        { vo: 'Zwei verpasste Einheiten hintereinander sind ein Gespräch wert.', line: '2× {r:verpasst} = nachfragen' },
      ] },
      { heading: 'Punkt 2', tag: 'Die Sätze', steps: [
        { vo: 'Punkt zwei: die Sätze. Steigen Gewicht oder Wiederholungen von Woche zu Woche?', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sets } },
        { vo: 'Wenn wochenlang nichts steigt, passt der Plan nicht mehr.', line: 'Wochenlang gleich? {y:Plan anpassen}' },
      ] },
      { heading: 'Punkt 3', tag: 'RPE', steps: [
        { vo: 'Punkt drei: das RPE. Ein neuner im letzten Satz heißt: noch eine Wiederholung im Tank.', item: { kind: 'stat', value: 'RPE 9', label: 'letzter Satz' }, screen: { shot: 'console-mobile/session-detail.png', focus: M.sets } },
        { vo: 'Liegt alles immer bei zehn, lieber das Gewicht halten.', line: 'Immer {r:RPE 10}? Gewicht {y:halten}' },
      ] },
      desk('session-review', R.setTable),
    ],
    outro: { ask: 'Was prüfst du als Erstes?', keyword: '1, 2 oder 3', sub: 'Teil 2: {y:Feedback}, das ankommt', vo: 'Was prüfst du als Erstes? Eins, zwei oder drei?' },
    post: 'Trainingsrückblick in drei Punkten: 1. wurde trainiert, 2. steigen Gewicht oder Wiederholungen, 3. wie hoch ist das RPE. In der ForgeForm Trainer-Konsole siehst du jeden Satz, den dein Kunde loggt. Link in Bio. ' + COACH,
  },
  // ───────────── For people training on their own (next round) ─────────────
  {
    id: 'app-funktionen', lang: 'de', title: 'ForgeForm in 5 Funktionen', audience: 'independent', category: 'product', series: 'ForgeForm',
    intro: { title: 'ForgeForm', tag: '5 Funktionen', vo: 'Fünf Funktionen von ForgeForm, die du jeden Tag nutzt.' },
    hooks: ['Training und Essen in {y:einer} App', 'Diese 5 Funktionen nutzt du {y:jeden Tag}', 'Plan, Sätze, Essen, Gewicht: {y:eine} App'],
    chapters: [
      { heading: 'Funktion 1', tag: 'Trainingsplan', steps: [
        { vo: 'Eins: dein Plan im Kalender. Heute steht Oberkörper A an.', item: { kind: 'screen', shot: 'trainee/plan.png', focus: R.planCalendar } },
      ] },
      { heading: 'Funktion 2', tag: 'Sätze tracken', steps: [
        { vo: 'Zwei: beim Training steht über jedem Satz, was du letztes Mal geschafft hast.', item: { kind: 'screen', shot: 'trainee/workout.png', focus: R.workoutCard } },
        { vo: 'Letztes Mal achtzig Kilo mal acht. Heute zweiundachtzigeinhalb.', line: 'Letztes Mal {y:80 kg × 8}, heute {g:82,5}' },
      ] },
      { heading: 'Funktion 3', tag: 'Barcode-Scanner', steps: [
        { vo: 'Drei: Barcode scannen statt schätzen. Hundertfünfzig Gramm Skyr, sechsundneunzig Kalorien.', item: { kind: 'screen', shot: 'trainee/scanned.png', focus: R.scannedCard } },
      ] },
      { heading: 'Funktion 4', tag: 'Ernährungstagebuch', steps: [
        { vo: 'Vier: Kalorien und Makros für den ganzen Tag, mit deinem Ziel daneben.', item: { kind: 'screen', shot: 'trainee/diary.png', focus: R.diaryCard } },
      ] },
      { heading: 'Funktion 5', tag: 'Gewichtstrend', steps: [
        { vo: 'Fünf: dein Gewicht als Trend über Wochen, nicht als einzelner Tag.', item: { kind: 'screen', shot: 'trainee/weight.png', focus: R.weightChart } },
        { vo: 'Dazu achthundertdreiundsiebzig Übungen mit Anleitung.', line: 'Dazu {y:873 Übungen} mit Anleitung' },
      ] },
    ],
    outro: { ask: 'Welche Funktion nutzt du am meisten?', sub: '', vo: 'Welche Funktion würdest du am meisten nutzen? Schreib es in die Kommentare.' },
    post: 'ForgeForm: Trainingsplan im Kalender, Sätze tracken mit dem letzten Mal direkt darüber, Barcode-Scanner, Ernährungstagebuch mit Makros und Gewichtstrend in einer App. Link in Bio. ' + SOLO,
  },
  {
    id: 'ober-unter-plan', lang: 'de', title: '4-Tage-Split Ober/Unter', audience: 'independent', category: 'education', series: 'Trainingspläne',
    intro: { title: '4-Tage-Split', tag: 'Ober / Unter', vo: 'Kein Plan fürs Gym? Dann nimm diesen hier.',
      items: [{ kind: 'exercise', name: 'Bankdrücken', muscle: 'Brust', dose: '4 × 6–8' }, { kind: 'exercise', name: 'Kniebeuge', muscle: 'Beine', dose: '4 × 5–8' }, { kind: 'exercise', name: 'Langhantelrudern', muscle: 'Rücken', dose: '4 × 8–10' }] },
    hooks: ['Jeder Muskel {y:2× pro Woche}', 'Der Plan für {y:jeden}, der keinen hat', '4 Tage. {y:Ganzer Körper.} Fertig.'],
    chapters: [
      { heading: 'Tag 1', tag: 'Oberkörper A', steps: [
        { vo: 'Tag eins, Oberkörper. Bankdrücken, vier Sätze mit sechs bis acht Wiederholungen.', item: { kind: 'exercise', name: 'Bankdrücken', muscle: 'Brust', dose: '4 × 6–8' }, screen: { shot: 'trainee/ex-bankdruecken.png', focus: R.exFirst } },
        { vo: 'Dazu vorgebeugtes Rudern mit der Langhantel, vier mal acht bis zehn.', item: { kind: 'exercise', name: 'Vorgebeugtes Rudern', muscle: 'Rücken', dose: '4 × 8–10' }, screen: { shot: 'trainee/ex-rudern.png', focus: R.exFirst } },
        { vo: 'Und Schulterdrücken, drei Sätze.', item: { kind: 'exercise', name: 'Schulterdrücken', muscle: 'Schultern', dose: '3 × 8–10' }, screen: { shot: 'trainee/ex-schulterdruecken.png', focus: R.exFirst } },
        { vo: 'Die Regel: immer gleich viel drücken wie ziehen.', line: '{y:Drücken} + {g:Ziehen} = ausgeglichen' },
      ] },
      { heading: 'Tag 2', tag: 'Unterkörper A', steps: [
        { vo: 'Tag zwei, Unterkörper. Kniebeuge, vier mal fünf bis acht.', item: { kind: 'exercise', name: 'Kniebeuge', muscle: 'Beine', dose: '4 × 5–8' }, screen: { shot: 'trainee/ex-kniebeuge.png', focus: R.exKniebeuge } },
        { vo: 'Rumänisches Kreuzheben für die Rückseite.', item: { kind: 'exercise', name: 'Rumänisches Kreuzheben', muscle: 'Beinbeuger', dose: '3 × 8–10' }, screen: { shot: 'trainee/ex-rdl.png', focus: R.exFirst } },
        { vo: 'Und Wadenheben zum Schluss.', item: { kind: 'exercise', name: 'Wadenheben', muscle: 'Waden', dose: '3 × 12–15' }, screen: { shot: 'trainee/ex-wadenheben.png', focus: R.exWaden } },
        { vo: 'Schwere Übungen zuerst, leichte am Ende.', line: '{y:Schwer} zuerst, {g:leicht} am Ende' },
      ] },
      { heading: 'Tag 3 + 4', tag: 'Variante B', steps: [
        { vo: 'Tag drei und vier: dieselben Muskeln, andere Übungen.', item: { kind: 'exercise', name: 'Schrägbankdrücken', muscle: 'Brust', dose: '3 × 8–10' }, screen: { shot: 'trainee/ex-schraegbank.png', focus: R.exFirst } },
        { vo: 'Latzug statt Rudern.', item: { kind: 'exercise', name: 'Breiter Latzug', muscle: 'Rücken', dose: '3 × 10–12' }, screen: { shot: 'trainee/ex-latzug.png', focus: R.exFirst } },
        { vo: 'Split-Kniebeuge mit Kurzhanteln statt Langhantel.', item: { kind: 'exercise', name: 'Split-Kniebeuge', muscle: 'Beine', dose: '3 × 8–10' }, screen: { shot: 'trainee/ex-split-kniebeuge.png', focus: R.exFirst } },
        { vo: 'Montag, Dienstag, Donnerstag, Freitag.', callout: 'Mo · Di · Do · Fr' },
      ] },
      { heading: 'Der Trick', tag: 'Progression', steps: [
        { vo: 'Und der eigentliche Trick: schlag jedes Mal das letzte Mal.', item: { kind: 'screen', shot: 'trainee/workout.png', focus: R.workoutCard } },
        { vo: 'Letztes Mal achtzig Kilo mal acht, heute zweiundachtzigeinhalb.', line: 'Letztes Mal {y:80 kg × 8}, heute {g:82,5 kg}' },
        { vo: 'Plus zweieinhalb Kilo. Jede Woche ein bisschen.', callout: '{y:+2,5 kg}' },
      ] },
    ],
    outro: { ask: 'Willst du den ganzen Plan?', keyword: 'Plan', sub: 'Teil 2: {y:Ernährung} dazu', vo: 'Willst du den ganzen Plan? Kommentier Plan.' },
    post: '4-Tage-Split Ober/Unter: jeder Muskel zweimal pro Woche, Mo/Di/Do/Fr. Kommentiere PLAN für den kompletten Plan. Getrackt mit ForgeForm (Link in Bio). #trainingsplan #oberkörperunterkörper ' + SOLO,
  },
  {
    id: 'protein-snacks', lang: 'de', title: '5 Protein-Snacks unter 200 kcal', audience: 'independent', category: 'education', series: 'Protein',
    intro: { title: 'Protein-Snacks', tag: 'unter 200 kcal', vo: 'Fünf Snacks mit zwanzig Gramm Protein und mehr.',
      items: [{ kind: 'food', name: 'Skyr', grams: 200, kcal: 128, protein: 20.7, bls: 'M710100' }, { kind: 'food', name: 'Thunfisch', grams: 120, kcal: 114, protein: 27.4, bls: 'T121902' }, { kind: 'food', name: 'Magerquark', grams: 200, kcal: 132, protein: 23.7, bls: 'M713100' }] },
    hooks: ['5 Snacks mit {y:20 g Protein} und mehr', 'Satt, {y:20 g Protein}, unter 200 kcal', 'Die Snacks, die {y:wirklich} Protein haben'],
    chapters: [
      { heading: 'Aus dem Kühlregal', tag: 'Milch', steps: [
        { vo: 'Zweihundert Gramm Skyr: zwanzig Gramm Protein, hundertachtundzwanzig Kalorien.', item: { kind: 'food', name: 'Skyr', grams: 200, kcal: 128, protein: 20.7, bls: 'M710100', says: '20 g Protein' }, screen: { shot: 'trainee/food-skyr.png', focus: R.protein2 } },
        { vo: 'Magerquark, gleiche Menge: vierundzwanzig Gramm.', item: { kind: 'food', name: 'Magerquark', grams: 200, kcal: 132, protein: 23.7, bls: 'M713100', says: '24 g Protein' }, screen: { shot: 'trainee/food-magerquark.png', focus: R.protein3 } },
        { vo: 'Körniger Frischkäse: auch vierundzwanzig.', item: { kind: 'food', name: 'Körniger Frischkäse', grams: 200, kcal: 146, protein: 23.6, bls: 'M711100', says: '24 g Protein' }, screen: { shot: 'trainee/food-koerniger-frischkaese.png', focus: R.protein2 } },
        { vo: 'Alle drei billig und in jedem Supermarkt.', line: '{g:Billig} und in {y:jedem} Supermarkt' },
      ] },
      { heading: 'Ohne Kühlschrank', tag: 'Dose + Tofu', steps: [
        { vo: 'Eine Dose Thunfisch im eigenen Saft: achtundzwanzig Gramm.', item: { kind: 'food', name: 'Thunfisch im Saft', grams: 120, kcal: 114, protein: 27.4, bls: 'T121902', says: '28 g Protein' }, screen: { shot: 'trainee/food-thunfisch.png', focus: R.protein2 } },
        { vo: 'Pflanzlich: hundertfünfzig Gramm Tofu, vierundzwanzig Gramm.', item: { kind: 'food', name: 'Tofu', grams: 150, kcal: 173, protein: 23.3, bls: 'H861000', says: '24 g Protein' }, screen: { shot: 'trainee/food-tofu.png', focus: R.protein1 } },
        { vo: 'Und alle fünf bleiben unter zweihundert Kalorien.', callout: 'Alle {y:unter 200 kcal}' },
      ] },
      { heading: 'Der Haken', tag: 'Abwiegen', steps: [
        { vo: 'Das gilt aber nur, wenn die Portion stimmt.', line: 'Nur wenn die {y:Portion} stimmt' },
        { vo: 'Darum scannen statt schätzen.', item: { kind: 'screen', shot: 'trainee/scanned.png', focus: R.scannedCard } },
        { vo: 'Die Werte stammen aus dem Bundeslebensmittelschlüssel.', note: 'Nährwerte: Bundeslebensmittelschlüssel (BLS)' },
      ] },
    ],
    outro: { ask: 'Willst du die Einkaufsliste?', keyword: 'Liste', sub: 'Teil 2: {y:Protein pro Tag}', vo: 'Willst du die Einkaufsliste? Kommentier Liste.' },
    post: '5 Snacks mit über 20 g Protein und unter 200 kcal: Skyr, Magerquark, körniger Frischkäse, Thunfisch, Tofu. Werte aus dem Bundeslebensmittelschlüssel (BLS). Kommentiere LISTE für die Einkaufsliste. App: ForgeForm, Link in Bio. #protein #proteinsnacks ' + SOLO,
  },
  {
    id: 'protein-rechnung', lang: 'de', title: 'Wie viel Protein du brauchst', audience: 'independent', category: 'education', series: 'Protein',
    intro: { title: 'Protein', tag: 'in 3 Schritten', vo: 'Wie viel Protein brauchst du? In drei Schritten.',
      items: [{ kind: 'stat', value: '1,6', label: 'g pro kg' }] },
    hooks: ['Wie viel du {y:wirklich} brauchst', 'Nein, keine {r:2 g pro Kilo}', 'Deine Zahl, {y:ausgerechnet}'],
    chapters: [
      { heading: 'Schritt 1', tag: 'Die Zahl', steps: [
        { vo: 'Schritt eins: die Zahl. Etwa eins Komma sechs Gramm pro Kilo Körpergewicht.', item: { kind: 'stat', value: '1,6 g', label: 'pro kg am Tag' }, screen: { shot: 'trainee/progress.png', focus: R.progressCard } },
        { vo: 'Mehr brachte in einer großen Auswertung von neunundvierzig Studien keinen zusätzlichen Muskelaufbau.', line: '{y:Mehr} brachte keinen {g:extra Muskel}', note: 'Morton et al., Br J Sports Med 2018 · 49 Studien' },
      ] },
      { heading: 'Schritt 2', tag: 'Dein Gewicht', steps: [
        { vo: 'Schritt zwei: mal dein Gewicht. Hier vierundachtzig Komma sechs Kilo.', item: { kind: 'stat', value: '84,6 kg', label: 'Körpergewicht' }, screen: { shot: 'trainee/weight.png', focus: R.weightChart } },
        { vo: 'Mal eins Komma sechs, das sind rund hundertfünfunddreißig Gramm am Tag.', item: { kind: 'stat', value: '135 g', label: 'Protein am Tag' } },
        { vo: 'Das ist dein Tagesziel.', line: '84,6 × 1,6 ≈ {y:135 g}' },
      ] },
      { heading: 'Schritt 3', tag: 'Aufteilen', steps: [
        { vo: 'Schritt drei: verteil es auf vier Mahlzeiten. Je etwa vierunddreißig Gramm.', callout: '4 × {y:34 g}' },
        { vo: 'Getrackt sieht das dann so aus.', item: { kind: 'screen', shot: 'trainee/diary.png', focus: R.diaryCard } },
      ] },
    ],
    outro: { ask: 'Speicher dir das für den nächsten Einkauf.', sub: 'Teil 2: {y:Protein-Snacks}', vo: 'Speicher dir das für den nächsten Einkauf.' },
    post: 'Etwa 1,6 g Protein pro kg Körpergewicht: darüber brachte mehr Protein in einer Meta-Analyse aus 49 Studien keinen zusätzlichen Muskelzuwachs (Morton et al., Br J Sports Med 2018). Bei 84,6 kg: rund 135 g am Tag, 4 × 34 g. App: ForgeForm, Link in Bio. #protein #muskelaufbau ' + SOLO,
  },
  {
    id: 'kalorien-fehler', lang: 'de', title: '3 Fehler beim Kalorienzählen', audience: 'independent', category: 'education', series: 'Kalorien',
    intro: { title: 'Kalorien zählen', tag: '3 Fehler', vo: 'Drei Fehler, wegen denen Kalorienzählen bei dir nicht klappt.',
      items: [{ kind: 'stat', value: '#1', label: 'Schätzen' }, { kind: 'stat', value: '#2', label: 'Kleinigkeiten' }, { kind: 'stat', value: '#3', label: 'Nur heute' }] },
    hooks: ['Warum es bei dir {r:nicht} funktioniert', 'Du zählst und {r:nichts} passiert?', 'Fehler Nr. 3 macht {y:fast jeder}'],
    chapters: [
      { heading: 'Fehler #1', tag: 'Schätzen', steps: [
        { vo: 'Fehler eins: Schätzen. In einer kleinen Studie aßen die Leute im Schnitt siebenundvierzig Prozent mehr, als sie aufschrieben.', item: { kind: 'stat', value: '47 %', label: 'mehr als notiert' } },
        { vo: 'Das ist eine kleine Gruppe, aber die Richtung ist klar.', note: 'Lichtman et al., NEJM 1992 · n = 10' },
        { vo: 'Darum: Barcode scannen. Hundertfünfzig Gramm Skyr, sechsundneunzig Kalorien.', item: { kind: 'screen', shot: 'trainee/scanned.png', focus: R.scannedCard } },
      ] },
      { heading: 'Fehler #2', tag: 'Kleinigkeiten', steps: [
        { vo: 'Fehler zwei: die Kleinigkeiten. Eine Handvoll Mandeln hat über hundertsechzig Kalorien.', item: { kind: 'food', name: 'Mandeln', grams: 30, kcal: 163, protein: 6.7, bls: 'H210100', says: '6,6 g Protein' }, screen: { shot: 'trainee/food-mandeln.png', focus: R.protein1 } },
        { vo: 'Die zählen genauso.', line: '{r:Nicht} geloggt heißt {y:trotzdem} gegessen' },
      ] },
      { heading: 'Fehler #3', tag: 'Nur heute', steps: [
        { vo: 'Fehler drei: nur auf heute schauen.', line: 'Ein Tag sagt {r:wenig}' },
        { vo: 'Was zählt, ist die Woche. Der Schnitt und die Tage im Ziel.', item: { kind: 'screen', shot: 'trainee/progress.png', focus: R.progressCard } },
        { vo: 'Schau auf die Woche, nicht auf den Tag.', callout: 'Die {y:Woche} zählt' },
      ] },
    ],
    outro: { ask: 'Welcher war es bei dir?', keyword: '1, 2 oder 3', sub: 'Teil 2: {y:Protein}', vo: 'Welcher Fehler war es bei dir? Eins, zwei oder drei?' },
    post: 'Schätzen, Kleinigkeiten vergessen, nur auf heute schauen. In einer kleinen Studie (Lichtman et al., NEJM 1992) aßen Teilnehmer im Schnitt 47 % mehr als notiert. Welcher Fehler war es bei dir? App: ForgeForm, Link in Bio. #kalorienzählen #abnehmen ' + SOLO,
  },
  {
    id: 'progression', lang: 'de', title: 'So wirst du jede Woche stärker', audience: 'independent', category: 'education', series: 'Krafttraining',
    intro: { title: 'Stärker werden', tag: 'jede Woche', vo: 'So wirst du jede Woche ein bisschen stärker.',
      items: [{ kind: 'exercise', name: 'Bankdrücken', muscle: 'Woche 1', dose: '80 × 8' }, { kind: 'exercise', name: 'Bankdrücken', muscle: 'Woche 3', dose: '82,5 × 8' }] },
    hooks: ['Das Prinzip, das {y:alles} entscheidet', 'Seit Monaten {r:dasselbe} Gewicht?', 'Stärker werden in {y:3 Wochen}'],
    chapters: [
      { heading: 'Woche 1', tag: 'Start', steps: [
        { vo: 'Woche eins: Bankdrücken, achtzig Kilo, acht Wiederholungen. Gerade so geschafft.', item: { kind: 'exercise', name: 'Bankdrücken', muscle: 'Woche 1', dose: '80 × 8' }, screen: { shot: 'trainee/ex-bankdruecken.png', focus: R.exFirst } },
        { vo: 'Das ist dein Startpunkt.', line: 'Dein {y:Startpunkt}' },
      ] },
      { heading: 'Woche 2', tag: '+1 Wiederholung', steps: [
        { vo: 'Woche zwei: gleiches Gewicht, eine Wiederholung mehr.', item: { kind: 'exercise', name: 'Bankdrücken', muscle: 'Woche 2', dose: '80 × 9' }, screen: { shot: 'trainee/ex-bankdruecken.png', focus: R.exFirst } },
        { vo: 'Erst die Wiederholungen hoch.', line: 'Erst {g:Wiederholungen} hoch' },
      ] },
      { heading: 'Woche 3', tag: '+2,5 kg', steps: [
        { vo: 'Woche drei: zweieinhalb Kilo mehr, zurück auf acht.', item: { kind: 'exercise', name: 'Bankdrücken', muscle: 'Woche 3', dose: '82,5 × 8' }, screen: { shot: 'trainee/workout.png', focus: R.workoutCard } },
        { vo: 'Dann das Gewicht. Das nennt man doppelte Progression.', callout: 'Doppelte {y:Progression}' },
      ] },
      { heading: 'Der Haken', tag: 'Notieren', steps: [
        { vo: 'Der Haken: das klappt nur, wenn du weißt, was letztes Mal war.', line: 'Nur wenn du {y:weißt}, was letztes Mal war' },
        { vo: 'Darum steht der letzte Satz direkt über dem nächsten.', item: { kind: 'screen', shot: 'trainee/workout.png', focus: R.workoutCard } },
      ] },
    ],
    outro: { ask: 'Schick das deinem {y:Trainingspartner}.', sub: 'Teil 2: {y:RPE} erklärt', vo: 'Schick das deinem Trainingspartner.' },
    post: 'Doppelte Progression: erst eine Wiederholung mehr, dann 2,5 kg mehr. Funktioniert nur, wenn du weißt, was letztes Mal war. App: ForgeForm, Link in Bio. #progressiveoverload #bankdrücken ' + SOLO,
  },
];
