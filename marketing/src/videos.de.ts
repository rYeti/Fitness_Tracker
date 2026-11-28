import { R } from './regions';
import type { VideoConfig } from './types';

// The primary set: German copy over German captures (public/marketing/screenshots/de/).
// Written the way a person posts, not the way a brand advertises: a line someone would say,
// first person where it's ForgeForm's founder talking about what he built, "du" where it's
// advice, and an ending that asks, prompts a save or a send, or just stops. The brand is the
// profile; inside the video it is one plain mention. The link and hashtags live in `post`,
// the upload description, where creators put them.
// Numbers on screen are the app's (seeded demo accounts, labelled "Demo") or a named study's.
// Lines in the founder's voice ("Ich hab … gebaut") are drafts for him to confirm or reword.
const TAGS_SOLO = '#fitness #krafttraining #kalorienzählen #ernährung #gym';
const TAGS_COACH = '#personaltrainer #onlinecoaching #fitnesscoach #coaching';

export const VIDEOS_DE: VideoConfig[] = [
  // ───────────── Wissen (40 %) ─────────────
  {
    id: 'protein-math', lang: 'de', title: 'Wie viel Protein brauchst du wirklich?', audience: 'independent', category: 'education',
    format: 'question → number → worked example → app', tempo: 'calm', music: 'glow',
    hooks: ['Wie viel Protein du wirklich brauchst (ohne Bro-Science)', 'Nein, du brauchst keine 2 g pro Kilo.', 'Die Protein-Frage, einmal mit Studie beantwortet'],
    scenes: [
      { type: 'hook', text: 'Wie viel Protein du wirklich brauchst (ohne Bro-Science)', shot: 'trainee/diary.png' },
      { type: 'counter', value: 1.6, decimals: 1, suffix: ' g/kg', label: 'pro Kilo Körpergewicht am Tag', source: 'Morton et al. 2018 · 49 Studien', caption: 'Mehr brachte in den Studien keinen extra Muskel.' },
      { type: 'statement', lines: ['Du wiegst 70 kg?', '70 × 1,6 = 112 g', 'Das ist dein Tagesziel.'] },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, caption: 'So sieht das getrackt aus. Jede Mahlzeit zählt mit.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressTiles, caption: 'Und am Ende zählt der Wochenschnitt.' },
      { type: 'cta', line: 'Speicher dir das für den nächsten Einkauf.', sub: 'App im Video: ForgeForm' },
    ],
    post: '1,6 g Protein pro kg Körpergewicht: darüber brachte mehr Protein in einer Meta-Analyse aus 49 Studien keinen zusätzlichen Muskelzuwachs (Morton et al., Br J Sports Med 2018). App im Video: ForgeForm, Link in Bio. #protein #muskelaufbau ' + TAGS_SOLO,
  },
  {
    id: 'calorie-guess', lang: 'de', title: 'Du isst wahrscheinlich mehr, als du denkst', audience: 'independent', category: 'education',
    format: 'surprising fact → why → fix', tempo: 'steady', music: 'pulse',
    hooks: ['Hör auf, deine Kalorien zu schätzen.', 'Was hat dieser Becher Skyr? Rate mal.', 'Du isst wahrscheinlich mehr, als du denkst.'],
    scenes: [
      { type: 'hook', text: 'Hör auf, deine Kalorien zu schätzen.', sub: 'Ernsthaft. Hier ist warum.', shot: 'trainee/diary.png' },
      { type: 'counter', value: 47, suffix: ' %', label: 'mehr gegessen als aufgeschrieben', source: 'Lichtman et al., NEJM 1992 · kleine Gruppe, n = 10', caption: 'Und das waren Leute, die sich Mühe gegeben haben.' },
      { type: 'statement', lines: ['Schätzen fühlt sich genau an.', 'Ist es meistens nicht.'] },
      { type: 'phone', shot: 'trainee/scanner.png', caption: 'Also: Barcode scannen statt raten.' },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, highlight: R.nutritionInfo, caption: '150 g Skyr = 96 kcal, 15 g Protein.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, caption: 'Steht direkt im Tagebuch.' },
      { type: 'cta', line: 'Mach das eine Woche lang. Du wirst staunen.', sub: 'App: ForgeForm' },
    ],
    post: 'In einer kleinen Studie (Lichtman et al., NEJM 1992) aßen Teilnehmer im Schnitt 47 % mehr, als sie notierten. Schätzen ist menschlich, Scannen ist genauer. App: ForgeForm, Link in Bio. ' + TAGS_SOLO,
  },
  {
    id: 'three-tracking-mistakes', lang: 'de', title: '3 Gründe, warum dein Kalorienzählen nicht funktioniert', audience: 'independent', category: 'education',
    format: 'numbered list with demo per item', tempo: 'steady', music: 'pulse',
    hooks: ['3 Gründe, warum dein Kalorienzählen nicht funktioniert', 'Du zählst Kalorien und nichts passiert?', 'Fehler Nr. 3 macht fast jeder.'],
    scenes: [
      { type: 'hook', text: '3 Gründe, warum dein Kalorienzählen nicht funktioniert', shot: 'trainee/diary.png' },
      { type: 'list', title: 'Wahrscheinlich einer davon:', items: ['1. Portionen nach Gefühl', '2. Snacks „zählen nicht“', '3. Nur auf heute schauen'] },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, label: 'Fix 1', caption: 'Wiegen oder scannen. Jede Portion hat ihre Gramm.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, label: 'Fix 2', caption: 'Snacks bekommen eine eigene Zeile. Mit Summe.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressTiles, highlight: R.progressTiles, label: 'Fix 3', caption: 'Wochenschnitt und Tage im Ziel. Das zählt.' },
      { type: 'cta', line: 'Welcher war’s bei dir? 1, 2 oder 3?', sub: 'App: ForgeForm' },
    ],
    post: 'Portionen nach Gefühl, Snacks vergessen, nur auf heute schauen. Welcher ist deiner? App im Video: ForgeForm, Link in Bio. ' + TAGS_SOLO,
  },
  {
    id: 'scale-panic', lang: 'de', title: 'Über Nacht mehr auf der Waage', audience: 'independent', category: 'education',
    format: 'myth → reality → demo', tempo: 'calm', music: 'glow',
    hooks: ['Über Nacht 0,5 kg mehr? Kein Grund zur Panik.', 'Die Waage lügt dich morgens an.', 'Warum dein Gewicht jeden Tag springt'],
    scenes: [
      { type: 'hook', text: 'Über Nacht 0,5 kg mehr? Kein Grund zur Panik.', shot: 'trainee/weight.png' },
      { type: 'statement', lines: ['Wasser.', 'Salz.', 'Was noch im Bauch ist.'], caption: 'Das wiegt alles mit. Jeden Morgen anders.' },
      { type: 'statement', lines: ['Ein Wiegen ist Rauschen.', 'Der Trend ist die Wahrheit.'] },
      { type: 'phone', shot: 'trainee/weight.png', focus: R.weightChart, caption: 'Zacken nach oben, über 8 Wochen trotzdem runter. (Demo)' },
      { type: 'cta', line: 'Wieg dich ruhig weiter. Aber schau auf die Linie.', sub: 'App: ForgeForm' },
    ],
    post: 'Dein Gewicht schwankt täglich: Wasser, Salz, Mageninhalt. Ein einzelnes Wiegen sagt wenig, der Trend über Wochen viel. App im Video: ForgeForm, Link in Bio. #abnehmen #gewichtsverlust ' + TAGS_SOLO,
  },
  {
    id: 'progressive-overload', lang: 'de', title: 'Warum du nicht stärker wirst', audience: 'independent', category: 'education',
    format: 'problem → principle → demo', tempo: 'steady', music: 'drive',
    hooks: ['Was hast du letzten Dienstag gedrückt?', 'Seit Monaten das gleiche Gewicht? Darum.', 'Warum du nicht stärker wirst'],
    scenes: [
      { type: 'hook', text: 'Was hast du letzten Dienstag gedrückt?', sub: 'Keine Ahnung? Genau da liegt’s.', shot: 'trainee/workout.png' },
      { type: 'statement', lines: ['Stärker werden heißt:', 'mehr als letztes Mal.'], caption: 'Mehr Gewicht oder mehr Wiederholungen.' },
      { type: 'statement', lines: ['Geht nur, wenn du weißt,', 'was letztes Mal war.'] },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.lastTime, highlight: R.lastTime, caption: 'Steht direkt über dem Satz: 80 kg × 8.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.weightReps, caption: 'Also heute 82,5 kg. Mehr Trick ist es nicht.' },
      { type: 'cta', line: 'Schick das deinem Trainingspartner.', sub: 'App: ForgeForm' },
    ],
    post: 'Progressive Overload heißt: ein bisschen mehr als letztes Mal. Dafür musst du wissen, was letztes Mal war. App im Video: ForgeForm, Link in Bio. #progressiveoverload #bankdrücken ' + TAGS_SOLO,
  },
  {
    id: 'rest-day-calories', lang: 'de', title: 'Gleiche Kalorien an Ruhetagen?', audience: 'trainers', category: 'education',
    format: 'coach question → option → how it looks', tempo: 'calm', music: 'glow',
    hooks: ['Coaches: gleiche Kalorien an Ruhetagen?', 'Ruhetag = weniger essen? Kommt drauf an.', 'Ein Kalorienziel oder zwei?'],
    scenes: [
      { type: 'hook', text: 'Coaches: gleiche Kalorien an Ruhetagen?', sub: 'So sieht’s mit zwei Zielen aus.', shot: 'console-desktop/nutrition.png' },
      { type: 'statement', lines: ['Trainingstag: mehr Energie.', 'Ruhetag: etwas weniger.'], caption: 'Der Wochenschnitt bleibt trotzdem im Plan.' },
      { type: 'zoom', shot: 'console-desktop/nutrition.png', focus: R.targets, label: 'In der Trainer Console:', caption: 'Training 1.850 kcal, Ruhetag 1.600. (Demo)' },
      { type: 'zoom', shot: 'console-desktop/nutrition.png', focus: R.ring, caption: 'Die Kundin sieht automatisch das Ziel des Tages.' },
      { type: 'cta', line: 'Wie macht ihr das: ein Ziel oder zwei?', sub: 'Trainer Console: app.forgeform.de' },
    ],
    post: 'Ein Kalorienziel für alle Tage oder getrennt für Trainings- und Ruhetage? Wie handhabt ihr das? In der ForgeForm Trainer Console geht beides. Link in Bio. ' + TAGS_COACH,
  },
  {
    id: 'rpe-explained', lang: 'de', title: 'Was RPE 8 wirklich heißt', audience: 'both', category: 'education',
    format: 'definition → scale → where it shows up', tempo: 'calm', music: 'glow',
    hooks: ['Was RPE 8 wirklich heißt', 'Dein Plan sagt „RPE 8“. Und jetzt?', 'Die Zahl, die deine Sätze ehrlich macht'],
    scenes: [
      { type: 'hook', text: 'Was RPE 8 wirklich heißt', shot: 'console-desktop/session-review.png' },
      { type: 'statement', lines: ['RPE = wie hart', 'sich der Satz angefühlt hat.'], caption: 'Skala von 6 bis 10.' },
      { type: 'list', title: 'Wie viele Wiederholungen noch drin waren:', items: ['RPE 10 → keine', 'RPE 9 → noch 1', 'RPE 8 → noch 2'] },
      { type: 'zoom', shot: 'console-desktop/session-review.png', focus: R.setTable, label: 'Pro Satz geloggt:', caption: 'Dein Coach sieht es neben Gewicht und Wiederholungen. (Demo)' },
      { type: 'cta', line: 'Speichern fürs nächste Training.', sub: 'App: ForgeForm' },
    ],
    post: 'RPE = Rate of Perceived Exertion. RPE 8 heißt: noch 2 Wiederholungen im Tank. App im Video: ForgeForm, Link in Bio. #rpe ' + TAGS_SOLO,
  },
  {
    id: 'bls-verified', lang: 'de', title: 'Woher die Nährwerte kommen', audience: 'independent', category: 'education',
    format: 'question → source → demo', tempo: 'steady', music: 'pulse',
    hooks: ['Woher kommen eigentlich die Kalorien in deiner App?', 'Wer hat diese Kalorien eigentlich gemessen?', '7.140 Lebensmittel. Alle mit Quelle.'],
    scenes: [
      { type: 'hook', text: 'Woher kommen eigentlich die Kalorien in deiner App?', shot: 'trainee/search.png' },
      { type: 'statement', lines: ['Von irgendwem eingetippt?', 'Oder nachgemessen?'] },
      { type: 'counter', value: 7140, label: 'Lebensmittel mit Werten aus dem BLS', source: 'Bundeslebensmittelschlüssel', caption: 'Die hab ich in ForgeForm eingebaut.' },
      { type: 'phone', shot: 'trainee/search.png', focus: R.verifiedList, highlight: R.verifiedList, caption: 'Erkennst du am Häkchen: Verifiziert.' },
      { type: 'cta', line: 'Wusstest du, dass es den BLS gibt?', sub: 'App: ForgeForm' },
    ],
    post: 'Der Bundeslebensmittelschlüssel (BLS) ist die deutsche Nährwertdatenbank. In ForgeForm stecken 7.140 Lebensmittel mit BLS-Werten, markiert als „Verifiziert“. Link in Bio. ' + TAGS_SOLO,
  },
  // ───────────── Produkt (30 %) ─────────────
  {
    id: 'checkin-autofill', lang: 'de', title: 'Der Check-in, der sich selbst ausfüllt', audience: 'trainers', category: 'product',
    format: 'founder shows a feature', tempo: 'steady', music: 'pulse',
    hooks: ['Coaches, das hier spart euch den Sonntagabend.', 'Der Check-in, den dein Kunde nicht ausfüllen muss.', 'Schluss mit „Wie war deine Woche?“'],
    scenes: [
      { type: 'hook', text: 'Coaches, das hier spart euch den Sonntagabend.', sub: 'Hab ich für meine App gebaut.', shot: 'console-desktop/client-sophie.png' },
      { type: 'desktop', shot: 'console-desktop/client-sophie.png', focus: R.checkinStats, caption: 'Der Wochen-Check-in füllt sich aus dem, was geloggt wurde.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.sessionsTile, caption: 'Einheiten: 4 von 4.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.kcalTile, caption: 'Kalorienschnitt vs. Ziel.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.proteinTile, caption: 'Tage im Proteinziel.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.weightTile, caption: 'Gewicht zur Vorwoche.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.answers, caption: 'Der Kunde beantwortet nur noch deine Fragen.' },
      { type: 'cta', line: 'Würdet ihr das nutzen? Ehrlich.', sub: 'Demodaten · ForgeForm Trainer Console' },
    ],
    post: 'Der wöchentliche Check-in kommt schon ausgefüllt an: Einheiten, Kalorienschnitt, Tage im Ziel, Gewichtstrend, aus dem, was dein Kunde in der App loggt. Feedback von Coaches ist sehr willkommen. ForgeForm Trainer Console, Link in Bio. ' + TAGS_COACH,
  },
  {
    id: 'roster-at-a-glance', lang: 'de', title: 'Wer rutscht diese Woche ab?', audience: 'trainers', category: 'product',
    format: 'visual search → find → act', tempo: 'steady', music: 'pulse',
    hooks: ['Einer dieser 6 Kunden springt gerade ab.', 'Wer rutscht ab? Du hast 3 Sekunden.', 'Coaches: findet ihr ihn?'],
    scenes: [
      { type: 'hook', text: 'Einer dieser 6 Kunden springt gerade ab.', sub: 'Siehst du ihn?', shot: 'console-desktop/dashboard.png' },
      { type: 'desktop', shot: 'console-desktop/dashboard.png', focus: R.roster, caption: 'Jeder Kunde mit seiner Trainingstreue dieser Woche.' },
      { type: 'zoom', shot: 'console-desktop/dashboard.png', focus: R.tomTile, highlight: R.tomTile, caption: 'Da: Tom, 35 %.' },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomSessions, caption: 'Reingeklickt: das hat er diese Woche wirklich gemacht.' },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomWaiting, caption: 'Kein Check-in. Nachricht geht direkt von hier.' },
      { type: 'cta', line: 'Wie merkt ihr gerade, wer abspringt?', sub: 'Demodaten · ForgeForm Trainer Console' },
    ],
    post: 'Alle Kunden auf einem Bildschirm, mit der Trainingstreue dieser Woche. Wer rot ist, bekommt heute eine Nachricht. (Demodaten) ForgeForm Trainer Console, Link in Bio. ' + TAGS_COACH,
  },
  {
    id: 'scan-to-log', lang: 'de', title: 'Essen loggen in 2 Tipps', audience: 'independent', category: 'product',
    format: 'fast feature showcase', tempo: 'punchy', music: 'drive',
    hooks: ['Essen loggen in 2 Tipps.', 'Tippst du dein Essen echt noch ab?', 'Scannen. Fertig.'],
    scenes: [
      { type: 'hook', text: 'Essen loggen in 2 Tipps.', shot: 'trainee/scanner.png' },
      { type: 'phone', shot: 'trainee/scanner.png', caption: 'Tipp 1: Barcode.' },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, caption: 'Kalorien und Makros sind schon da.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, caption: 'Tipp 2: eintragen. Das war’s.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressTiles, caption: 'Und am Ende der Woche: Schnitt und Tage im Ziel.' },
      { type: 'phone', shot: 'trainee/search.png', focus: R.verifiedList, caption: 'Kein Barcode? 7.140 geprüfte Lebensmittel.' },
      { type: 'cta', line: 'Wie loggst du gerade dein Essen?', sub: 'App: ForgeForm, kostenlos' },
    ],
    post: 'Barcode scannen, Portion prüfen, eintragen. Ohne Barcode: 7.140 Lebensmittel mit BLS-Werten. ForgeForm, kostenlos im Play Store, Link in Bio. ' + TAGS_SOLO,
  },
  {
    id: 'session-review', lang: 'de', title: '„Ja, hab trainiert.“', audience: 'trainers', category: 'product',
    format: 'claim → proof', tempo: 'steady', music: 'drive',
    hooks: ['„Ja, hab trainiert.“ Sicher?', 'Coaches: glaubt ihr jeden Satz?', 'Vertrauen ist gut. Sätze sind besser.'],
    scenes: [
      { type: 'hook', text: '„Ja, hab trainiert.“ Sicher?', shot: 'console-desktop/session-review.png' },
      { type: 'desktop', shot: 'console-desktop/session-review.png', focus: R.history, caption: 'Jede Einheit: gemacht, übersprungen oder verpasst.' },
      { type: 'zoom', shot: 'console-desktop/session-review.png', focus: R.setTable, caption: 'Jeder Satz: Wiederholungen, Gewicht, RPE.' },
      { type: 'statement', lines: ['Keine Screenshots.', 'Kein „vertrau mir“.'] },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.weightReps, label: 'Beim Kunden:', caption: 'Einmal am Handy geloggt, ihr seht es beide.' },
      { type: 'cta', line: 'Zu viel Kontrolle oder genau richtig?', sub: 'Demodaten · ForgeForm Trainer Console' },
    ],
    post: 'Der Kunde loggt seine Sätze in der App, du siehst sie im Trainingsrückblick: Wiederholungen, Gewicht, RPE. Zu viel Kontrolle oder genau richtig? ForgeForm Trainer Console, Link in Bio. ' + TAGS_COACH,
  },
  {
    id: 'gym-walkthrough', lang: 'de', title: 'Ein ganzes Training in einer App', audience: 'independent', category: 'product',
    format: 'app walkthrough', tempo: 'steady', music: 'drive',
    hooks: ['Ein ganzes Training in einer App. 20 Sekunden.', 'Keine Notizen-App mehr im Gym.', 'Planen, heben, tracken.'],
    scenes: [
      { type: 'hook', text: 'Ein ganzes Training in einer App. 20 Sekunden.', shot: 'trainee/plan.png' },
      { type: 'phone', shot: 'trainee/plan.png', focus: R.calendar, label: 'Plan', caption: 'Der Split läuft als Zyklus. Heute: Oberkörper A.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.lastTime, label: 'Heben', caption: 'Jeder Satz, mit den Werten vom letzten Mal.' },
      { type: 'phone', shot: 'trainee/library.png', label: 'Übungen', caption: '873 Übungen mit Anleitung. Eigene gehen auch.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressChart, label: 'Fortschritt', caption: 'Und so sieht’s nach ein paar Wochen aus.' },
      { type: 'cta', line: 'Was nutzt du gerade im Gym?', sub: 'App: ForgeForm, kostenlos' },
    ],
    post: 'Trainingsplan als Zyklus, jeder Satz mit den Werten vom letzten Mal, 873 Übungen auf Deutsch. ForgeForm, kostenlos im Play Store, Link in Bio. #trainingsplan ' + TAGS_SOLO,
  },
  // ───────────── Alltagsprobleme (20 %) ─────────────
  {
    id: 'whatsapp-chaos', lang: 'de', title: 'Coaching über WhatsApp', audience: 'trainers', category: 'problem',
    format: 'before → after', tempo: 'punchy', music: 'drive',
    hooks: ['Coaches, wenn euer WhatsApp so aussieht…', 'Dein Coaching-Business lebt in einem Gruppenchat.', 'Sonntag, 21 Uhr, Coaching über WhatsApp:'],
    scenes: [
      { type: 'hook', text: 'Coaches, wenn euer WhatsApp so aussieht…' },
      { type: 'chaos', title: 'Sonntag, 21 Uhr:', messages: ['beine gemacht 💪', 'mittag vergessen einzutragen sorry', 'gewicht 84,2 oder 84,6 kp', 'können wir donnerstag schieben?', 'wie viele sätze nochmal?', 'foto vom abendessen 📷', 'was war mein ziel?', 'heute ausgelassen, morgen wieder'], caption: 'Training, Gewicht und Ausreden, alles in einem Chat.', duration: 4.2 },
      { type: 'compare', left: { title: 'Vorher:', lines: ['Hochscrollen', 'In Tabelle kopieren', '„Wie war’s?“ fragen'] }, right: { title: 'Nachher:', shot: 'console-mobile/dashboard.png', focus: R.mobileKpis }, caption: 'Ein Bildschirm. Alle Kunden. Diese Woche.', duration: 4.2 },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomWaiting, label: 'Chat bleibt:', caption: 'Gleich neben den Daten. Verschlüsselt, Ende zu Ende.' },
      { type: 'cta', line: 'Markier einen Coach, der das braucht.', sub: 'ForgeForm Trainer Console' },
    ],
    post: 'Training, Gewicht, Essen und Ausreden in einem Chatverlauf. In der ForgeForm Trainer Console siehst du alle Kunden auf einem Bildschirm, der Chat ist Ende-zu-Ende-verschlüsselt. Link in Bio. ' + TAGS_COACH,
  },
  {
    id: 'sunday-checkins-pov', lang: 'de', title: 'POV: Sonntagabend, Check-ins offen', audience: 'trainers', category: 'problem',
    format: 'POV → relatable → solution', tempo: 'steady', music: 'pulse',
    hooks: ['POV: Sonntag, 21 Uhr, 20 Check-ins offen.', 'Coaches, wie lange brauchst du für Check-ins?', 'Dein Wochenende ist kein Check-in-Büro.'],
    scenes: [
      { type: 'hook', text: 'POV: Sonntag, 21 Uhr, 20 Check-ins offen.' },
      { type: 'statement', lines: ['Chat öffnen.', 'Zahlen suchen.', 'Rechnen. Mal 20.'], duration: 3.8 },
      { type: 'desktop', shot: 'console-desktop/check-ins.png', focus: R.checkinList, caption: 'Oder: ein Eingang für alle Check-ins.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.sessionsTile, caption: 'Die Zahlen der Woche stehen schon drin.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.answers, caption: 'Lesen. Antworten. Geprüft. Nächster.' },
      { type: 'cta', line: 'Wie lange brauchst du pro Check-in?', sub: 'Demodaten · ForgeForm Trainer Console' },
    ],
    post: 'Check-ins, die schon die Zahlen der Woche enthalten, in einem Eingang für alle Kunden. Wie lange brauchst du gerade pro Check-in? ForgeForm Trainer Console, Link in Bio. ' + TAGS_COACH,
  },
  {
    id: 'spreadsheet-coach', lang: 'de', title: 'Ein Programm, 12 Tabellen', audience: 'trainers', category: 'problem',
    format: 'pain → build once → assign many', tempo: 'steady', music: 'pulse',
    hooks: ['Coaches: wie viele Tabellen-Tabs sind gerade offen?', 'Ein Programm, 12 Tabellen. Kennst du?', 'Einmal bauen. Allen zuweisen.'],
    scenes: [
      { type: 'hook', text: 'Coaches: wie viele Tabellen-Tabs sind gerade offen?' },
      { type: 'list', title: 'Jeder neue Kunde:', items: ['Tabelle duplizieren', 'Alle Tabs umbenennen', 'Link nochmal schicken'] },
      { type: 'desktop', shot: 'console-desktop/programmes.png', focus: R.programmeHeader, caption: 'Stattdessen: Programm einmal in die Bibliothek.' },
      { type: 'zoom', shot: 'console-desktop/programmes.png', focus: R.assignButton, highlight: R.assignButton, caption: 'Zuweisen. Jeder Kunde bekommt eine eigene Kopie.' },
      { type: 'phone', shot: 'trainee/plan.png', focus: R.calendar, label: 'Beim Kunden:', caption: 'Landet direkt im Trainingskalender.' },
      { type: 'cta', line: 'Wie viele Tabs hast du gerade offen?', sub: 'ForgeForm Trainer Console' },
    ],
    post: 'Ein Programm einmal bauen und beliebig vielen Kunden zuweisen, jeder bekommt seine eigene Kopie im Trainingskalender. ForgeForm Trainer Console, Link in Bio. ' + TAGS_COACH,
  },
  // ───────────── Direkte Werbung (10 %) ─────────────
  {
    id: 'two-ways-to-train', lang: 'de', title: 'Mit Coach oder allein', audience: 'both', category: 'promo',
    format: 'split screen', tempo: 'steady', music: 'drive',
    hooks: ['Mit Coach oder allein: dieselbe App.', 'Du hast einen Coach? Oder trainierst allein?', 'Zwei Arten zu trainieren. Eine App.'],
    scenes: [
      { type: 'hook', text: 'Mit Coach oder allein: dieselbe App.', shot: 'trainee/plan.png' },
      { type: 'split', left: { label: 'Allein', shot: 'trainee/plan.png' }, right: { label: 'Als Coach', shot: 'console-mobile/dashboard.png' }, caption: 'Selbst planen. Oder Kunden coachen.', duration: 4 },
      { type: 'phone', shot: 'client/profile.png', focus: R.yourCoach, highlight: R.yourCoach, label: 'Mit Coach:', caption: 'Code eingeben, dein Coach sieht, was du loggst.' },
      { type: 'phone', shot: 'console-mobile/client-sophie.png', focus: R.mobileCheckin, label: 'Als Coach:', caption: 'Die Woche deiner Kunden, auch am Handy.' },
      { type: 'statement', lines: ['Ihre App loggt.', 'Deine Console zeigt.'] },
      { type: 'cta', line: 'Und du? Coach oder allein?', sub: 'App: ForgeForm' },
    ],
    post: 'Allein trainieren oder als Coach Kunden betreuen, beides in ForgeForm: Die App deines Kunden ist die Datenquelle deiner Trainer Console. Link in Bio. ' + TAGS_SOLO + ' ' + TAGS_COACH,
  },
  {
    id: 'one-app-everything', lang: 'de', title: 'Alles in einer App', audience: 'both', category: 'promo',
    format: 'fast montage', tempo: 'punchy', music: 'drive',
    hooks: ['Training, Essen, Gewicht, Coach. Alles in einer App.', 'Lösch 4 Apps. Behalte eine.', 'Alles, was du trackst, an einem Ort.'],
    scenes: [
      { type: 'hook', text: 'Training, Essen, Gewicht, Coach. Alles in einer App.', shot: 'trainee/plan.png' },
      { type: 'montage', shots: [
        { shot: 'trainee/plan.png', label: 'Planen' }, { shot: 'trainee/workout.png', label: 'Heben' },
        { shot: 'trainee/scanner.png', label: 'Scannen' }, { shot: 'trainee/diary.png', label: 'Essen' },
        { shot: 'trainee/weight.png', label: 'Wiegen' }, { shot: 'trainee/progress.png', label: 'Fortschritt' },
        { shot: 'console-desktop/dashboard.png', label: 'Coachen' },
      ], duration: 9.1 },
      { type: 'statement', lines: ['Deutsch oder Englisch.', 'Handy oder Browser.'], caption: 'Android oder Web-App.', duration: 3.4 },
      { type: 'cta', line: 'Welche 4 Apps nutzt du gerade dafür?', sub: 'ForgeForm, kostenlos' },
    ],
    post: 'Trainingsplan, Ernährungstagebuch mit Barcode-Scanner, Gewichtsverlauf und Coach in einer App, auf Deutsch. ForgeForm, kostenlos im Play Store, Link in Bio. ' + TAGS_SOLO,
  },
];
