import { M, R } from '../regions';
import type { InfoReel } from './types';

// German reels, made for TikTok first (docs/marketing/video-engine.md §13–15): the viewer's own
// problem in the first second, then the app solving it, no narrator, about 20 seconds.
// Food values are BLS per-100 g figures from the app's own list (fittnes_tracker/assets/data/
// verified_foods_de.json), scaled to the portion; qa.mjs recomputes them from that file.
// App screens show the seeded demo accounts and say so. Opinions are worded as opinions.
const SOLO = '#fitness #krafttraining #gym #ernährung #fitnesstipps';
const COACH = '#personaltrainer #onlinecoaching #fitnesscoach #coaching';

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
  {
    id: 'ruhetag-ziele', lang: 'de', title: 'Kalorien am Ruhetag', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true,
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
    id: 'programm-bibliothek', lang: 'de', title: 'Ein Plan, viele Kunden', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true,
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
    id: 'trainingsrueckblick', lang: 'de', title: '„Lief gut“ reicht nicht', audience: 'trainers', category: 'problem', series: 'Für Coaches', silent: true,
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
    id: 'konsole-funktionen', lang: 'de', title: 'Die Trainer-Konsole in 20 Sekunden', audience: 'trainers', category: 'product', series: 'Für Coaches', silent: true,
    intro: { title: 'Trainer-Konsole', tag: '6 Funktionen', vo: 'Alles in einer Konsole:' },
    hooks: ['Coaching in {r:fünf} verschiedenen Apps?', 'Die Konsole in {y:20 Sekunden}', '6 Funktionen, {y:eine} Konsole'],
    pain: ['Chat · Check-ins', 'Tabelle · Trainingspläne', 'Formular · Ernährung', 'Notiz · Ziele pro Kunde', 'E-Mail · Einladungen'],
    chapters: [
      { heading: 'Teil 1', tag: 'Kunden', steps: [
        { vo: 'Alle Kunden auf einen Blick.', item: { kind: 'screen', shot: 'console-mobile/dashboard.png', focus: M.roster } },
        { vo: 'Check-ins mit Zahlen, schon ausgefüllt.', item: { kind: 'screen', shot: 'console-mobile/client-sophie.png', focus: M.checkinStats } },
        { vo: 'Ernährungsziele, auch für Ruhetage.', item: { kind: 'screen', shot: 'console-mobile/nutrition.png', focus: M.targets } },
      ] },
      { heading: 'Teil 2', tag: 'Training', steps: [
        { vo: 'Jeder geloggte Satz mit RPE.', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sets } },
        { vo: 'Programme einmal bauen, oft zuweisen.', item: { kind: 'screen', shot: 'console-mobile/programmes.png', focus: M.programme } },
        { vo: 'Kunden per Link einladen.', item: { kind: 'screen', shot: 'console-mobile/invite.png', focus: M.inviteSheet } },
        { vo: 'Am Handy und im Browser.', item: { kind: 'screen', shot: 'console-desktop/dashboard.png', focus: R.roster } },
      ] },
    ],
    outro: { ask: 'Welche Funktion fehlt dir noch?', sub: '', vo: 'Welche Funktion fehlt dir noch?' },
    post: 'Die ForgeForm Trainer-Konsole: Kundenübersicht, Check-ins mit ausgefüllten Zahlen, Ernährungsziele auch für Ruhetage, jeder geloggte Satz mit RPE, Programmbibliothek und Einladung per Link. Am Handy und im Browser. Link in Bio. ' + COACH,
  },
  // ───────────── For coaches, second set (§16): the formats the first set didn't cover ─────────────
  {
    id: 'montag-routine', lang: 'de', title: 'Montag, 8 Uhr', audience: 'trainers', category: 'product', series: 'Für Coaches', silent: true,
    intro: { title: 'Montag', tag: '8 Uhr', vo: 'Oder so:' },
    hooks: ['Montag, 8 Uhr: {r:wer} hat letzte Woche trainiert?', 'Wochenstart mit {r:23 ungelesenen} Chats?', 'Dein Montag als Coach, {y:in vier Schritten}'],
    pain: ['Chat · 23 ungelesene Nachrichten', 'Tabelle · Trainingslog_KW48.xlsx', 'Chat · Lena: Screenshot vom Training', 'Notiz · Wer fehlt noch?', 'Kalender · 9:00 erster Kunde'],
    chapters: [
      { heading: 'Teil 1', tag: 'Montag', steps: [
        { vo: '8:00 Die Woche in drei Zahlen.', item: { kind: 'screen', shot: 'console-mobile/dashboard.png', focus: M.kpis } },
        { vo: '8:02 Vier Check-ins zu prüfen.', item: { kind: 'screen', shot: 'console-mobile/check-ins.png', focus: M.inbox } },
        { vo: '8:05 Tom liegt bei 34 %.', item: { kind: 'stat', value: '34 %', label: 'Trainingstreue, 28 Tage' }, screen: { shot: 'console-mobile/client-tom.png', focus: M.tomAdherence } },
        { vo: '8:06 Nachricht an Tom.', item: { kind: 'screen', shot: 'console-mobile/client-tom.png', focus: M.tomWaiting } },
        { vo: 'Erledigt, bevor der erste Kunde kommt.', callout: 'Erledigt vor 9.' },
      ] },
    ],
    outro: { ask: 'Wie startest du deine Coaching-Woche?', sub: '', vo: 'Wie startest du deine Coaching-Woche?' },
    post: 'Montagmorgen in der ForgeForm Trainer-Konsole: Kunden, Trainingstreue und Einheiten der Woche oben auf dem Dashboard, die Check-ins in einem Eingang, wer abrutscht in Rot, und von dort direkt die Nachricht. Link in Bio. ' + COACH,
  },
  {
    id: 'trainingstreue-ampel', lang: 'de', title: 'Wen du zuerst anschreibst', audience: 'trainers', category: 'education', series: 'Für Coaches', silent: true,
    intro: { title: 'Trainingstreue', tag: 'die Ampel', vo: 'Lies die Ampel:' },
    hooks: ['Welchen Kunden schreibst du {y:zuerst} an?', 'Nicht jeder Kunde braucht dich {y:heute}', 'Grün, gelb, rot: {y:so liest du es}'],
    pain: ['Sophie · 100 %', 'Markus · 88 %', 'Daniel · 59 %', 'Tom · 34 %', 'Notiz · Wem schreib ich zuerst?'],
    chapters: [
      { heading: 'Teil 1', tag: 'Ampel', steps: [
        { vo: 'Ab 80 %: grün. Läuft.', item: { kind: 'screen', shot: 'console-mobile/dashboard.png', focus: M.roster } },
        { vo: '50 bis 79 %: gelb. Nachfragen.', item: { kind: 'stat', value: '59 %', label: 'Trainingstreue, 28 Tage' }, screen: { shot: 'console-mobile/dashboard-roster.png', focus: M.danielTile } },
        { vo: 'Unter 50 %: rot. Heute anschreiben.', item: { kind: 'stat', value: '34 %', label: 'Trainingstreue, 28 Tage' }, screen: { shot: 'console-mobile/client-tom.png', focus: M.tomAdherence } },
        { vo: 'Deine Zeit zuerst für Rot, nicht für Grün.', callout: 'Rot zuerst.' },
      ] },
    ],
    outro: { ask: 'Ab wie viel Prozent wirst du nervös?', sub: '', vo: 'Ab wie viel Prozent wirst du nervös?' },
    post: 'Die Trainingstreue der letzten 28 Tage als Ampel: ab 80 % grün, 50 bis 79 % gelb, unter 50 % rot. In der ForgeForm Trainer-Konsole steht sie an jedem Kunden, damit du weißt, wen du heute anschreibst. Link in Bio. ' + COACH,
  },
  {
    id: 'ernaehrung-einblick', lang: 'de', title: '„Ich ess eh gesund“', audience: 'trainers', category: 'product', series: 'Für Coaches', silent: true,
    intro: { title: 'Ernährung', tag: 'was drin ist', vo: 'Oder du siehst es:' },
    hooks: ['„Ich ess eh gesund.“ {r:Wirklich?}', 'Was isst dein Kunde {y:wirklich}?', 'Ernährung coachen ohne {r:Essensfotos} im Chat'],
    pain: ['Kunde · „Ich ess eh gesund“', 'Chat · Foto vom Mittagessen', 'Chat · Foto vom Abendessen', 'Kunde · „So 1.800 kcal, glaub ich“', 'Notiz · Protein nachfragen'],
    chapters: [
      { heading: 'Teil 1', tag: 'Ernährung', steps: [
        { vo: 'Jede Mahlzeit, die dein Kunde einträgt.', item: { kind: 'screen', shot: 'console-mobile/nutrition-2.png', focus: M.meals } },
        { vo: 'Kalorien gegen das Ziel des Tages.', item: { kind: 'stat', value: '1.586', label: 'von 1.850 kcal' }, screen: { shot: 'console-mobile/nutrition.png', focus: M.ring } },
        { vo: 'Protein: 133 von 130 g.', item: { kind: 'stat', value: '133 g', label: 'Protein, Ziel 130 g' }, screen: { shot: 'console-mobile/nutrition.png', focus: M.macros } },
        { vo: 'Du fragst nach, mit Zahlen.', callout: 'Nachfragen mit Zahlen.' },
      ] },
    ],
    outro: { ask: 'Wie checkst du die Ernährung deiner Kunden?', sub: '', vo: 'Wie checkst du die Ernährung deiner Kunden?' },
    post: 'Statt Essensfotos im Chat: in der ForgeForm Trainer-Konsole siehst du jede Mahlzeit, die dein Kunde einträgt, die Kalorien gegen das Ziel des Tages und Protein, Kohlenhydrate und Fett. Link in Bio. ' + COACH,
  },
  {
    id: 'rpe-lesen', lang: 'de', title: 'RPE im Log lesen', audience: 'trainers', category: 'education', series: 'Für Coaches', silent: true,
    intro: { title: 'RPE', tag: 'richtig lesen', vo: 'Lies die RPE:' },
    hooks: ['RPE 9 im Log. {r:Und jetzt?}', 'Was dir die {y:RPE} deines Kunden sagt', '8, 8, 7 Wiederholungen: {r:zu schwer?}'],
    pain: ['Kunde · „War schwer“', 'Kunde · „Ging so“', 'Kunde · „Letzter Satz war hart“', 'Notiz · Gewicht erhöhen?', 'Kunde · „Weiß nicht mehr“'],
    chapters: [
      { heading: 'Teil 1', tag: '3 Sätze', steps: [
        { vo: 'RPE 7: noch drei Wiederholungen im Tank.', item: { kind: 'stat', value: 'RPE 7', label: 'Satz 1 · 8 × 70 kg' }, screen: { shot: 'console-mobile/session-detail.png', focus: M.set1 } },
        { vo: 'RPE 8: noch zwei.', item: { kind: 'stat', value: 'RPE 8', label: 'Satz 2 · 8 × 70 kg' }, screen: { shot: 'console-mobile/session-detail.png', focus: M.set2 } },
        { vo: 'RPE 9 und nur 7 Wiederholungen: unter der Vorgabe.', item: { kind: 'stat', value: 'RPE 9', label: 'Satz 3 · 7 × 70 kg' }, screen: { shot: 'console-mobile/session-detail.png', focus: M.set3 } },
        { vo: 'Nächste Woche: Gewicht halten.', callout: 'Gewicht halten.' },
      ] },
    ],
    outro: { ask: 'Lässt du deine Kunden RPE loggen?', sub: '', vo: 'Lässt du deine Kunden RPE loggen?' },
    post: 'RPE nach Wiederholungen im Tank: 10 = keine mehr, 9 = eine, 8 = zwei, 7 = drei. 8, 8 und 7 Wiederholungen bei RPE 7, 8 und 9 heißt: das Gewicht passt, steigern erst, wenn alle Sätze in der Vorgabe liegen. In der ForgeForm Trainer-Konsole siehst du jeden Satz deines Kunden mit RPE. Link in Bio. ' + COACH,
  },
  {
    id: 'kundenakte', lang: 'de', title: 'Ein Kunde, eine Seite', audience: 'trainers', category: 'product', series: 'Für Coaches', silent: true,
    intro: { title: 'Kundenakte', tag: 'eine Seite', vo: 'Alles auf einer Seite:' },
    hooks: ['Wie läuft es bei Sophie {y:wirklich}?', 'Ein Kunde, {r:fünf Orte} für seine Daten?', 'Alles über einen Kunden, {y:eine} Seite'],
    pain: ['Chat · Sophie: Gewicht 66,2', 'Tabelle · Sophie_Gewicht.xlsx', 'Notiz · Sophie Plan seit 6.10.', 'Formular · Check-in Sophie', 'Chat · Sophie: „Schlaf eher mies“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Sophie', steps: [
        { vo: 'Der Check-in der Woche.', item: { kind: 'screen', shot: 'console-mobile/client-sophie.png', focus: M.checkinStats } },
        { vo: 'Trainingstreue und Gewicht.', item: { kind: 'stat', value: '100 %', label: 'Trainingstreue, 28 Tage' }, screen: { shot: 'console-mobile/client-sophie-2.png', focus: M.sophieTiles } },
        { vo: 'Der Gewichtsverlauf seit Oktober.', item: { kind: 'screen', shot: 'console-mobile/client-sophie-2.png', focus: M.sophieWeight } },
        { vo: 'Ihr Plan, seit wann er läuft.', item: { kind: 'screen', shot: 'console-mobile/client-sophie-2.png', focus: M.sophiePlan } },
        { vo: 'Eine Seite pro Kunde.', callout: 'Eine Seite pro Kunde.' },
      ] },
    ],
    outro: { ask: 'Wo liegen die Daten deiner Kunden gerade?', sub: '', vo: 'Wo liegen die Daten deiner Kunden gerade?' },
    post: 'Ein Kunde, eine Seite: in der ForgeForm Trainer-Konsole stehen der Check-in der Woche, Trainingstreue, Gewicht und Gewichtsverlauf und der laufende Plan untereinander. Link in Bio. ' + COACH,
  },
  {
    id: 'kunden-limit', lang: 'de', title: 'Was am Kundenlimit passiert', audience: 'trainers', category: 'promo', series: 'Für Coaches', silent: true,
    intro: { title: 'Kundenlimit', tag: 'ehrlich', vo: 'So läuft es:' },
    hooks: ['Mehr Kunden als dein Tarif? {y:Niemand fliegt raus.}', 'Was passiert bei {r:Kunde Nr. 31}?', 'Abo ausgelaufen. {r:Kunden weg?}'],
    pain: ['„Was passiert bei Kunde 31?“', '„Werden Kunden gelöscht?“', '„Downgrade = Daten weg?“', 'AGB · Seite 7, Absatz 4'],
    chapters: [
      { heading: 'Teil 1', tag: 'Limit', steps: [
        { vo: 'Du siehst, wie viele Plätze belegt sind.', item: { kind: 'screen', shot: 'console-mobile/invite.png', focus: M.inviteSheet } },
        { vo: 'Über dem Limit: keine neuen Einladungen.', line: 'Über dem Limit: {r:keine neuen} Einladungen.' },
        { vo: 'Deine bestehenden Kunden bleiben.', line: 'Bestehende Kunden {g:bleiben}.' },
        { vo: 'Abo ausgelaufen: 14 Tage Übergang, dann nur lesen.', item: { kind: 'stat', value: '14 Tage', label: 'Übergang, dann nur lesen' }, screen: { shot: 'console-mobile/invite.png', focus: M.inviteSheet } },
        { vo: 'Gelöscht wird nichts.', callout: 'Gelöscht wird nichts.' },
      ] },
    ],
    outro: { ask: 'Was war dir beim Tarif am wichtigsten?', sub: '', vo: 'Was war dir beim Tarif am wichtigsten?' },
    post: 'So funktioniert das Kundenlimit der ForgeForm Trainer-Konsole: über dem Limit kannst du niemanden neu einladen, bestehende Kunden bleiben. Läuft dein Abo aus, hast du 14 Tage Übergang, danach ist die Konsole nur noch lesbar. Gelöscht wird nichts. Link in Bio. ' + COACH,
  },
  {
    id: 'pro-fuer-kunden', lang: 'de', title: 'Pro für deine Kunden', audience: 'trainers', category: 'promo', series: 'Für Coaches', silent: true,
    intro: { title: 'Pro', tag: 'für deine Kunden', vo: 'Mit bezahltem Tarif:' },
    hooks: ['Dein Tarif gibt {y:jedem Kunden} Pro', '„Muss ich die App {r:kaufen}?“ Nein.', 'Ein Tarif, {y:Pro} für alle Kunden'],
    pain: ['Kunde · „Muss ich die App kaufen?“', 'Kunde · „Was kostet Premium?“', 'Kunde · „Noch eine App bezahlen?“', 'Notiz · App-Kosten erklären'],
    chapters: [
      { heading: 'Teil 1', tag: 'Pro', steps: [
        { vo: 'Dein Kunde tritt in seiner App bei.', item: { kind: 'screen', shot: 'client/profile.png', focus: R.yourCoach } },
        { vo: 'Solo, Pro oder Studio: jeder Kunde hat Pro.', item: { kind: 'stat', value: 'Pro', label: 'für jeden Kunden' }, screen: { shot: 'console-mobile/invite.png', focus: M.inviteSheet } },
        { vo: 'Du auch.', line: '{y:Du} auch.' },
        { vo: 'Im Free-Tarif: Konsole ja, Pro nein.', line: 'Free: Konsole {g:ja}, Pro {r:nein}.' },
        { vo: 'Ein Tarif für dich und deine Kunden.', callout: 'Pro inklusive.' },
      ] },
    ],
    outro: { ask: 'Was sagen deine Kunden zu App-Kosten?', sub: '', vo: 'Was sagen deine Kunden zu App-Kosten?' },
    post: 'Mit einem bezahlten Tarif der ForgeForm Trainer-Konsole (Solo, Pro oder Studio) haben du und jeder Kunde, den du betreust, ForgeForm Pro, solange dein Tarif läuft. Im Free-Tarif gibt es die Konsole ohne Pro. Link in Bio. ' + COACH,
  },
  // ───────────── For people training on their own ─────────────
  {
    id: 'app-funktionen', lang: 'de', title: 'Eine App statt drei', audience: 'independent', category: 'product', series: 'ForgeForm', silent: true,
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
    id: 'ober-unter-plan', lang: 'de', title: '4-Tage-Split Ober/Unter', audience: 'independent', category: 'education', series: 'Trainingspläne', silent: true,
    intro: { title: '4-Tage-Split', tag: 'Ober / Unter', vo: '4 Tage, fertig:' },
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
    post: '4-Tage-Split Ober/Unter: Mo + Do Oberkörper (Bankdrücken 4×6–8, Rudern 4×8–10, Schulterdrücken 3×8–10), Di + Fr Unterkörper (Kniebeuge 4×5–8, Rumänisches Kreuzheben 3×8–10). Kommentier PLAN für den ganzen Plan. App: ForgeForm, Link in Bio. ' + SOLO,
  },
  {
    id: 'protein-snacks', lang: 'de', title: '5 Protein-Snacks unter 200 kcal', audience: 'independent', category: 'education', series: 'Protein', silent: true,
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
    id: 'protein-rechnung', lang: 'de', title: 'Wie viel Protein du brauchst', audience: 'independent', category: 'education', series: 'Protein', silent: true,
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
    id: 'kalorien-fehler', lang: 'de', title: '3 Fehler beim Kalorienzählen', audience: 'independent', category: 'education', series: 'Kalorien', silent: true,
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
    id: 'progression', lang: 'de', title: 'So wirst du jede Woche stärker', audience: 'independent', category: 'education', series: 'Krafttraining', silent: true,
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
  // ───────────── For people training on their own, second set (§16) ─────────────
  {
    id: 'waage-panik', lang: 'de', title: 'Die Waage schwankt', audience: 'independent', category: 'education', series: 'Abnehmen', silent: true,
    intro: { title: 'Waage', tag: 'Tag oder Trend', vo: 'Schau auf den Trend:' },
    hooks: ['Waage {r:höher} als vorgestern? {y:Kein Fett.}', 'Plus 100 Gramm über Nacht. {r:Panik?}', 'Die Waage schwankt. {y:Das ist normal.}'],
    pain: ['Waage · Freitag 84,5 kg', 'Waage · Sonntag 84,6 kg', '„Ich hab doch kaum gegessen!“', '„Diät abbrechen?“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Waage', steps: [
        { vo: 'Freitag 84,5, Sonntag 84,6 kg.', item: { kind: 'stat', value: '+0,1 kg', label: 'in zwei Tagen' }, screen: { shot: 'trainee/weight.png', focus: R.weightLog } },
        { vo: 'Ein Kilo Fett speichert rund 7.700 Kalorien.', line: '1 kg Fett ≈ {y:7.700 kcal}' },
        { vo: 'Was über Nacht schwankt, ist vor allem Wasser.', line: 'Über Nacht schwankt vor allem {b:Wasser}.' },
        { vo: 'Der Trend seit September: abwärts.', item: { kind: 'screen', shot: 'trainee/weight.png', focus: R.weightChart } },
        { vo: 'Wiege dich oft, lies den Trend.', callout: 'Trend statt Tageswert.' },
      ] },
    ],
    outro: { ask: 'Wie oft stellst du dich auf die Waage?', sub: '', vo: 'Wie oft stellst du dich auf die Waage?' },
    post: '100 Gramm mehr über Nacht sind kein Fett: ein Kilo Körperfett speichert rund 7.700 kcal, was von Tag zu Tag schwankt, ist vor allem Wasser und Darminhalt. Wiege dich regelmäßig und schau auf den Verlauf, nicht auf den Tag. ForgeForm zeigt dir dein Gewicht als Trend. Link in Bio. #abnehmen #waage ' + SOLO,
  },
  {
    id: 'abnehmen-tempo', lang: 'de', title: 'Wie schnell abnehmen?', audience: 'independent', category: 'education', series: 'Abnehmen', silent: true,
    intro: { title: 'Abnehmen', tag: 'welches Tempo', vo: 'Die Faustregel:' },
    hooks: ['Wie schnell {y:solltest} du abnehmen?', '{r:3 kg} pro Woche? Lieber nicht.', 'Dein Abnehm-Tempo in {y:15 Sekunden}'],
    pain: ['„10 kg in 4 Wochen!“', '„Nur noch 800 kcal am Tag“', 'Waage · −3 kg, dann +2 kg', '„Warum bin ich so schlapp?“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Tempo', steps: [
        { vo: '0,5 bis 1 % deines Gewichts pro Woche.', item: { kind: 'stat', value: '0,5–1 %', label: 'Körpergewicht pro Woche' }, screen: { shot: 'trainee/weight.png', focus: R.weightChart } },
        { vo: 'Bei 84,6 kg: 0,4 bis 0,85 kg pro Woche.', line: '84,6 kg → {y:0,4–0,85 kg} pro Woche' },
        { vo: 'Schneller kostet eher Muskeln und Kraft.', line: 'Schneller kostet {r:Muskeln}.' },
        { vo: 'Ein Verlauf wie dieser: stetig abwärts.', item: { kind: 'screen', shot: 'trainee/weight.png', focus: R.weightChart } },
        { vo: 'Stetig schlägt schnell.', callout: 'Stetig schlägt schnell.' },
      ] },
    ],
    outro: { ask: 'Wie schnell nimmst du gerade ab?', sub: '', vo: 'Wie schnell nimmst du gerade ab?' },
    post: 'Etwa 0,5 bis 1 % des Körpergewichts pro Woche: bei schnellerem Abnehmen geht eher Muskelmasse und Kraft verloren (Helms, Aragon, Fitschen, J Int Soc Sports Nutr 2014). Bei 84,6 kg sind das 0,4 bis 0,85 kg pro Woche. ForgeForm zeigt dir dein Gewicht als Verlauf. Link in Bio. #abnehmen #diät ' + SOLO,
  },
  {
    id: 'makros-kcal', lang: 'de', title: '4, 4, 9', audience: 'independent', category: 'education', series: 'Kalorien', silent: true,
    intro: { title: 'Makros', tag: 'kcal pro Gramm', vo: '4, 4, 9:' },
    hooks: ['Kalorien passen. {r:Und die Makros?}', 'Warum Fett so {r:schnell} Kalorien macht', '4, 4, 9: die {y:wichtigsten} Zahlen beim Essen'],
    pain: ['„Kalorien passen doch!“', '„Was sind nochmal Makros?“', '„Nüsse sind doch gesund“', '„Ein Schuss Öl zählt nicht“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Makros', steps: [
        { vo: 'Der Tag: 2.086 von 2.200 Kalorien.', item: { kind: 'stat', value: '2.086', label: 'von 2.200 kcal' }, screen: { shot: 'trainee/diary.png', focus: R.diaryKcal } },
        { vo: 'Protein: 4 Kalorien pro Gramm.', item: { kind: 'stat', value: '176 g', label: 'Protein × 4 = 704 kcal' }, screen: { shot: 'trainee/diary.png', focus: R.diaryProtein } },
        { vo: 'Kohlenhydrate: auch 4.', item: { kind: 'stat', value: '232 g', label: 'Kohlenhydrate × 4 = 928 kcal' }, screen: { shot: 'trainee/diary.png', focus: R.diaryCarbs } },
        { vo: 'Fett: 9 pro Gramm. Mehr als doppelt so viel.', item: { kind: 'stat', value: '40 g', label: 'Fett × 9 = 360 kcal' }, screen: { shot: 'trainee/diary.png', focus: R.diaryFat } },
        { vo: 'Darum zählen bei Öl und Nüssen die Gramm.', callout: 'Fett: 9 kcal pro Gramm.' },
      ] },
    ],
    outro: { ask: 'Kanntest du 4, 4, 9?', sub: '', vo: 'Kanntest du 4, 4, 9?' },
    post: 'Protein und Kohlenhydrate haben rund 4 kcal pro Gramm, Fett 9. Darum machen Öl und Nüsse so schnell Kalorien. ForgeForm zeigt dir Kalorien und Makros für den ganzen Tag. Link in Bio. #makros #kalorienzählen ' + SOLO,
  },
  {
    id: 'naehrwerte-quelle', lang: 'de', title: 'Woher die Nährwerte kommen', audience: 'independent', category: 'education', series: 'Kalorien', silent: true,
    intro: { title: 'Nährwerte', tag: 'woher?', vo: 'Hier kommen sie her:' },
    hooks: ['Woher kommen die Kalorien {y:in deiner App}?', 'Wer hat diese Nährwerte {r:eingetippt}?', '{y:7.140} geprüfte Lebensmittel, eine Quelle'],
    pain: ['Eintrag · „Hähnchen 50 kcal“', 'Eintrag · „Hähnchen 300 kcal“', 'Eintrag · „Hähnchen (von Mama)“', '„Welcher stimmt denn jetzt?“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Quelle', steps: [
        { vo: 'Verifiziert heißt: aus dem Bundeslebensmittelschlüssel.', item: { kind: 'screen', shot: 'trainee/search.png', focus: R.verifiedList } },
        { vo: '7.140 Lebensmittel vom Max Rubner-Institut.', item: { kind: 'stat', value: '7.140', label: 'Lebensmittel, BLS 4.0' }, screen: { shot: 'trainee/search.png', focus: R.verifiedList } },
        { vo: 'Magerquark, 200 g: 24 g Protein.', item: { kind: 'food', name: 'Magerquark', grams: 200, kcal: 132, protein: 23.7, bls: 'M713100', says: '24 g Protein' }, screen: { shot: 'trainee/food-magerquark.png', focus: R.protein3 } },
        { vo: 'Geprüfte Werte, nicht geraten.', callout: 'Geprüft statt geraten.' },
      ] },
    ],
    outro: { ask: 'Vertraust du den Werten in deiner App?', sub: '', vo: 'Vertraust du den Werten in deiner App?' },
    post: 'Lebensmittel mit dem Häkchen „Verifiziert“ kommen in ForgeForm aus dem Bundeslebensmittelschlüssel (BLS 4.0, Max Rubner-Institut): 7.140 Lebensmittel mit geprüften Nährwerten. Link in Bio. #ernährung #kalorienzählen ' + SOLO,
  },
  {
    id: 'barcode-scan', lang: 'de', title: 'Scannen statt schätzen', audience: 'independent', category: 'product', series: 'ForgeForm', silent: true,
    intro: { title: 'Barcode', tag: 'scannen', vo: 'Scannen statt schätzen:' },
    hooks: ['Kalorien {r:schätzen}? Scan den Barcode.', 'Essen loggen {y:ohne Abtippen}', 'Nie wieder Nährwerte {r:umrechnen}'],
    pain: ['„Skyr hat so ca. 100 kcal?“', 'Packung · Nährwerte pro 100 g', 'Taschenrechner · 150 × 0,64', '„Ach, trag ich später ein“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Scan', steps: [
        { vo: 'Kamera auf den Barcode.', item: { kind: 'screen', shot: 'trainee/scanner.png', focus: R.scannerCode } },
        { vo: 'Die Nährwerte für deine Portion.', item: { kind: 'stat', value: '96 kcal', label: 'Skyr natur, 150 g' }, screen: { shot: 'trainee/scanned.png', focus: R.scannedKcal } },
        { vo: 'Eintragen, direkt ins Frühstück.', item: { kind: 'screen', shot: 'trainee/scanned.png', focus: R.scannedButton } },
        { vo: 'Scannen, eintragen, fertig.', callout: 'Scannen. Eintragen.' },
      ] },
    ],
    outro: { ask: 'Was scannst du als Erstes?', sub: '', vo: 'Was scannst du als Erstes?' },
    post: 'Barcode scannen statt Nährwerte abtippen: ForgeForm rechnet Kalorien und Makros auf deine Portion um und trägt sie in die Mahlzeit ein. Link in Bio. #kalorienzählen ' + SOLO,
  },
  {
    id: 'uebungsbibliothek', lang: 'de', title: '873 Übungen', audience: 'independent', category: 'product', series: 'Krafttraining', silent: true,
    intro: { title: 'Übungen', tag: 'mit Anleitung', vo: 'Schau nach:' },
    hooks: ['Wie ging die Übung {r:nochmal}?', '{y:873} Übungen, jede mit Anleitung', 'Übung vergessen? {y:Steht drin.}'],
    pain: ['Gym · „Wie ging breiter Latzug?“', 'Video · 12 Minuten für eine Übung', 'Notiz · Name der Übung vergessen', 'Gym · Gerät besetzt, Alternative?'],
    chapters: [
      { heading: 'Teil 1', tag: 'Bibliothek', steps: [
        { vo: '873 Übungen, nach Muskel sortiert.', item: { kind: 'stat', value: '873', label: 'Übungen in der App' }, screen: { shot: 'trainee/library.png', focus: R.libraryList } },
        { vo: 'Suchen: breiter Latzug.', item: { kind: 'screen', shot: 'trainee/ex-latzug.png', focus: R.exFirst } },
        { vo: 'Jede mit kurzer Anleitung.', item: { kind: 'screen', shot: 'trainee/ex-wadenheben.png', focus: R.exWaden } },
        { vo: 'Fehlt eine? Eigene Übung erstellen.', item: { kind: 'screen', shot: 'trainee/library.png', focus: R.libraryCreate } },
        { vo: 'Nachschauen statt raten.', callout: 'Nachschauen statt raten.' },
      ] },
    ],
    outro: { ask: 'Welche Übung musst du immer nachschauen?', sub: '', vo: 'Welche Übung musst du immer nachschauen?' },
    post: '873 Übungen in ForgeForm, nach Muskelgruppe sortiert, jede mit kurzer Anleitung, und eigene Übungen, wenn eine fehlt. Link in Bio. #krafttraining ' + SOLO,
  },
  {
    id: 'training-loggen', lang: 'de', title: 'Ein Training, Satz für Satz', audience: 'independent', category: 'product', series: 'Krafttraining', silent: true,
    intro: { title: 'Training', tag: 'Satz für Satz', vo: 'So läuft es:' },
    hooks: ['Training loggen {y:ohne} Notizen-App', 'Was hattest du letzte Woche {r:drauf}?', 'Ein ganzes Training in {y:20 Sekunden}'],
    pain: ['Notizen · Brust 80 × 8 ??', 'Notizen · Mi: Beine (?)', '„Was hatte ich letzte Woche?“', 'Screenshot · alter Plan'],
    chapters: [
      { heading: 'Teil 1', tag: 'Training', steps: [
        { vo: 'Heute: Oberkörper A. Training starten.', item: { kind: 'screen', shot: 'trainee/plan.png', focus: R.todayWorkout } },
        { vo: 'Übung 1 von 4: Bankdrücken.', item: { kind: 'screen', shot: 'trainee/workout.png', focus: R.workoutHeader } },
        { vo: 'Darüber: was du letztes Mal geschafft hast.', item: { kind: 'screen', shot: 'trainee/workout.png', focus: R.lastTime } },
        { vo: 'Heute 82,5 kg, 8 Wiederholungen. Nächster Satz.', item: { kind: 'stat', value: '82,5 × 8', label: 'heute, Satz 1' }, screen: { shot: 'trainee/workout.png', focus: R.weightReps } },
        { vo: 'Gespeichert, Satz für Satz.', callout: 'Satz für Satz.' },
      ] },
    ],
    outro: { ask: 'Wie loggst du dein Training gerade?', sub: '', vo: 'Wie loggst du dein Training gerade?' },
    post: 'Ein Training in ForgeForm: Plan im Kalender, Training starten, Übung für Übung, und über jedem Satz steht, was du letztes Mal geschafft hast. Link in Bio. #krafttraining #gym ' + SOLO,
  },
  // ───────────── For both: what the app is (§16) ─────────────
  {
    id: 'coach-oder-solo', lang: 'de', title: 'Mit Coach oder allein', audience: 'both', category: 'product', series: 'ForgeForm', silent: true,
    intro: { title: 'ForgeForm', tag: 'zwei Wege', vo: 'Beides geht:' },
    hooks: ['Mit Coach oder allein: {y:dieselbe App}', 'Du brauchst keinen Coach. {y:Aber du kannst.}', 'Allein trainieren oder {y:mit Coach}?'],
    pain: ['App 1 · Tracker für dich', 'App 2 · die App deines Coaches', 'Coach · „Schick mal dein Training“', 'Screenshot · Tagebuch für den Coach'],
    chapters: [
      { heading: 'Allein', tag: 'du', steps: [
        { vo: 'Allein: dein Plan, deine Sätze.', item: { kind: 'screen', shot: 'trainee/plan.png', focus: R.planCalendar } },
        { vo: 'Dein Essen, deine Makros.', item: { kind: 'screen', shot: 'trainee/diary.png', focus: R.diaryCard } },
      ] },
      { heading: 'Mit Coach', tag: 'ihr beide', steps: [
        { vo: 'Mit Coach: ein Code, und ihr seid verbunden.', item: { kind: 'screen', shot: 'client/profile.png', focus: R.yourCoach } },
        { vo: 'Dein Coach sieht jeden Satz.', item: { kind: 'screen', shot: 'console-mobile/session-detail.png', focus: M.sets } },
        { vo: 'Eine App, zwei Wege.', callout: 'Eine App. Zwei Wege.' },
      ] },
    ],
    outro: { ask: 'Trainierst du allein oder mit Coach?', sub: '', vo: 'Trainierst du allein oder mit Coach?' },
    post: 'ForgeForm funktioniert allein (Plan, Sätze, Ernährung, Gewicht) und mit Coach: mit einem Code verbunden, sieht dein Coach dein Training und deine Ernährung in der Trainer-Konsole. Link in Bio. ' + SOLO,
  },
  {
    id: 'ein-tag', lang: 'de', title: 'Ein Tag, eine App', audience: 'independent', category: 'promo', series: 'ForgeForm', silent: true,
    intro: { title: 'Ein Tag', tag: 'mit ForgeForm', vo: 'Ein Tag, eine App:' },
    hooks: ['Ein ganzer Fitness-Tag in {y:einer} App', 'Waage, Essen, Training: {y:ein} Ort', 'So sieht ein Tag {y:geloggt} aus'],
    pain: ['7:00 · Waagen-App', '12:30 · Kalorien-App', '18:00 · Notizen: Bankdrücken?', '21:00 · „Genug Protein heute?“'],
    chapters: [
      { heading: 'Teil 1', tag: 'Ein Tag', steps: [
        { vo: '7:00 Wiegen: 84,6 kg.', item: { kind: 'stat', value: '84,6 kg', label: 'aktuelles Gewicht' }, screen: { shot: 'trainee/weight.png', focus: R.weightChart } },
        { vo: '12:30 Skyr scannen: 15 g Protein.', item: { kind: 'stat', value: '15 g', label: 'Protein, Skyr 150 g' }, screen: { shot: 'trainee/scanned.png', focus: R.scannedProtein } },
        { vo: '18:00 Bankdrücken, letztes Mal 80 × 8.', item: { kind: 'screen', shot: 'trainee/workout.png', focus: R.lastTime } },
        { vo: '21:00 2.086 von 2.200 kcal.', item: { kind: 'stat', value: '2.086', label: 'von 2.200 kcal' }, screen: { shot: 'trainee/diary.png', focus: R.diaryCard } },
        { vo: 'Ein Tag, alles drin.', callout: 'Alles in einer App.' },
      ] },
    ],
    outro: { ask: 'Was loggst du jeden Tag?', sub: '', vo: 'Was loggst du jeden Tag?' },
    post: 'Gewicht, Essen per Barcode, Training mit dem letzten Mal über jedem Satz und die Kalorien des Tages: alles in ForgeForm. Link in Bio. ' + SOLO,
  },
];
