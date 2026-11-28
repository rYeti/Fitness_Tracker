import { R } from './regions';
import type { VideoConfig } from './types';

// The primary set: German copy over German captures (public/marketing/screenshots/de/).
// Same ids, structure and evidence as the English set in videos.ts; the copy is written
// for German, not translated word for word, and speaks "du" like the app does.
// Numbers on screen come from the captured app (seeded demo accounts, labelled
// "Demodaten") or from a study named on screen.
const GP = 'Kostenlos bei Google Play';
const TC = 'Trainer Console · app.forgeform.de';

export const VIDEOS_DE: VideoConfig[] = [
  // ───────────── Wissen (40 %) ─────────────
  {
    id: 'protein-math', lang: 'de', title: 'Wie viel Protein brauchst du wirklich?', audience: 'independent', category: 'education',
    format: 'question → number → worked example → app', style: 'blueprint', tempo: 'calm', music: 'glow',
    hooks: ['Wie viel Protein brauchst du wirklich?', '2 g pro Kilo? Brauchst du wahrscheinlich nicht.', 'Die Protein-Zahl, die fast alle falsch haben'],
    scenes: [
      { type: 'hook', text: 'Wie viel Protein brauchst du wirklich?', emphasis: 'wirklich?', sub: 'Eine Zahl aus 49 Studien.' },
      { type: 'counter', value: 1.6, decimals: 1, suffix: ' g/kg', label: 'pro Kilo Körpergewicht und Tag', source: 'Morton et al., Br J Sports Med 2018 · 49 Studien, 1.863 Personen', caption: 'Mehr Protein brachte dort keine zusätzlichen Muskeln.' },
      { type: 'statement', lines: ['70 kg Körpergewicht', '× 1,6', '≈ 112 g am Tag'], emphasis: '112', caption: '70 kg? Dann ungefähr 112 g Protein.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, label: 'Dein Tag, getrackt', caption: 'Jede Mahlzeit zählt live aufs Tagesprotein.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressTiles, caption: 'Der 7-Tage-Schnitt zeigt, ob du es wirklich schaffst.' },
      { type: 'cta', line: 'Protein tracken, ohne zu rechnen.', sub: GP },
    ],
  },
  {
    id: 'calorie-guess', lang: 'de', title: 'Du isst wahrscheinlich mehr, als du denkst', audience: 'independent', category: 'education',
    format: 'surprising fact → why → fix', style: 'noir', tempo: 'steady', music: 'pulse',
    hooks: ['Kalorien schätzen? Du liegst wahrscheinlich daneben.', 'Wie viele Kalorien hat dieser Becher Skyr?', 'Selbst Disziplinierte verschätzen sich so stark'],
    scenes: [
      { type: 'hook', text: 'Kalorien schätzen? Du liegst wahrscheinlich daneben.', emphasis: 'daneben.', sub: 'Auch wenn du dir Mühe gibst.' },
      { type: 'counter', value: 47, suffix: ' %', label: 'mehr gegessen als notiert, in einer kleinen Studiengruppe', source: 'Lichtman et al., NEJM 1992 (n = 10)', caption: 'Das Gedächtnis ist großzügig. Das Etikett nicht.' },
      { type: 'phone', shot: 'trainee/scanner.png', label: 'Barcode scannen', caption: 'Also nicht schätzen. Scannen.' },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, highlight: R.nutritionInfo, caption: '150 g Skyr: 96 kcal, 15 g Protein. Genau.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, caption: 'Und schon steht es in der Tagessumme.' },
      { type: 'cta', line: 'Nicht schätzen. Scannen.', sub: GP },
    ],
  },
  {
    id: 'three-tracking-mistakes', lang: 'de', title: '3 Fehler, die Kalorienzählen nutzlos machen', audience: 'independent', category: 'education',
    format: 'numbered list with demo per item', style: 'paper', tempo: 'steady', music: 'pulse',
    hooks: ['3 Fehler, die Kalorienzählen nutzlos machen', 'Du trackst, aber nichts passiert?', 'Fehler Nr. 3 macht fast jeder'],
    scenes: [
      { type: 'hook', text: '3 Fehler, die Kalorienzählen nutzlos machen', emphasis: 'nutzlos', peek: 'trainee/diary.png' },
      { type: 'list', title: 'Lass das sein:', items: ['Portionen schätzen', 'Snacks weglassen', 'Nur auf heute schauen'] },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, label: 'Lösung 1', caption: 'Scannen oder wiegen. Jede Portion hat ihre Gramm.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, label: 'Lösung 2', caption: 'Snacks sind eine eigene Mahlzeit, mit eigener Summe.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressTiles, highlight: R.progressTiles, label: 'Lösung 3', caption: 'Schau auf die Woche: Schnitt und Tage im Ziel.' },
      { type: 'cta', line: 'Die Woche zählt, nicht der Tag.', sub: GP },
    ],
  },
  {
    id: 'scale-panic', lang: 'de', title: 'Ein schwerer Morgen ist kein Fett', audience: 'independent', category: 'education',
    format: 'myth → reality → demo', style: 'slate', tempo: 'calm', music: 'glow',
    hooks: ['Über Nacht ein halbes Kilo mehr? Erst lesen.', 'Die Waage hat dich heute angelogen.', 'Warum dein Gewicht grundlos springt'],
    scenes: [
      { type: 'hook', text: 'Über Nacht ein halbes Kilo mehr? Erst lesen.', emphasis: 'Nacht' },
      { type: 'statement', lines: ['Wasser, Salz, Essen im Bauch.', 'Dein Gewicht schwankt täglich.'], emphasis: 'täglich.', caption: 'Schwankungen von Tag zu Tag sind normal.' },
      { type: 'statement', lines: ['Ein Wiegen ist Rauschen.', 'Der Trend ist das Signal.'], emphasis: 'Trend', caption: 'Also: die Linie zählt, nicht der Punkt.' },
      { type: 'phone', shot: 'trainee/weight.png', focus: R.weightChart, label: 'Gewichtstrend', caption: 'Mal hoch, über acht Wochen runter. (Demodaten)' },
      { type: 'cta', line: 'Den Trend sehen, nicht die Panik.', sub: GP },
    ],
  },
  {
    id: 'progressive-overload', lang: 'de', title: 'Warum du nicht stärker wirst', audience: 'independent', category: 'education',
    format: 'problem → principle → demo', style: 'ember', tempo: 'steady', music: 'drive',
    hooks: ['Was hast du letzten Dienstag gedrückt?', 'Warum du nicht stärker wirst', 'Seit Wochen die gleichen Gewichte?'],
    scenes: [
      { type: 'hook', text: 'Was hast du letzten Dienstag gedrückt?', emphasis: 'Dienstag', sub: 'Keine Ahnung? Genau da liegt’s.' },
      { type: 'statement', lines: ['Stärker = ein bisschen', 'mehr als letztes Mal.'], emphasis: 'mehr', caption: 'Mehr Gewicht oder mehr Wiederholungen.' },
      { type: 'statement', lines: ['Du schlägst keine Zahl,', 'die du nicht notiert hast.'], emphasis: 'nicht', caption: 'Das Gedächtnis sagt „ungefähr gleich“.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.lastTime, highlight: R.lastTime, label: 'Letztes Mal', caption: 'Das letzte Mal steht direkt über dem Satz: 80 kg × 8.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.weightReps, caption: 'Heute also 82,5. Mehr Trick ist es nicht.' },
      { type: 'cta', line: 'Schlag jedes Mal das letzte Mal.', sub: GP },
    ],
  },
  {
    id: 'rest-day-calories', lang: 'de', title: 'Ruhetage: gleich viele Kalorien oder weniger?', audience: 'trainers', category: 'education',
    format: 'coach question → option → how it looks', style: 'blueprint', tempo: 'calm', music: 'glow',
    hooks: ['Coaches: an Ruhetagen gleich viele Kalorien?', 'Sollen Kunden an Ruhetagen weniger essen?', 'Ein Kalorienziel oder zwei?'],
    scenes: [
      { type: 'hook', text: 'Coaches: an Ruhetagen gleich viele Kalorien?', emphasis: 'Ruhetagen', sub: 'Manche von euch setzen zwei Ziele.' },
      { type: 'statement', lines: ['Trainingstag: mehr Energie.', 'Ruhetag: etwas weniger.'], emphasis: 'weniger.', caption: 'So bleibt der Wochenschnitt im Plan.' },
      { type: 'zoom', shot: 'console-desktop/nutrition.png', focus: R.targets, label: 'Trainer Console', caption: 'Beides setzen: 1.850 kcal Training, 1.600 Ruhe. (Demokundin)' },
      { type: 'zoom', shot: 'console-desktop/nutrition.png', focus: R.ring, caption: 'Die App der Kundin nimmt das passende Ziel.' },
      { type: 'cta', line: 'Ziele, die dem Trainingsplan folgen.', sub: TC },
    ],
  },
  {
    id: 'rpe-explained', lang: 'de', title: 'Was RPE 8 wirklich bedeutet', audience: 'both', category: 'education',
    format: 'definition → scale → where it shows up', style: 'paper', tempo: 'calm', music: 'glow',
    hooks: ['Was bedeutet RPE 8 eigentlich?', 'Dein Coach sagt „RPE 8“. Das heißt es.', 'Die Zahl, die Sätze ehrlich macht'],
    scenes: [
      { type: 'hook', text: 'Was bedeutet RPE 8 eigentlich?', emphasis: 'RPE 8' },
      { type: 'statement', lines: ['RPE = wie schwer', 'sich der Satz anfühlte.'], emphasis: 'anfühlte.', caption: 'Subjektive Belastung, auf einer Skala von 6 bis 10.' },
      { type: 'list', title: 'Wiederholungen im Tank:', items: ['RPE 10 → keine', 'RPE 9 → noch eine', 'RPE 8 → noch zwei'] },
      { type: 'zoom', shot: 'console-desktop/session-review.png', focus: R.setTable, label: 'Trainer Console', caption: 'Pro Satz loggen, dein Coach sieht es. (Demokunde)' },
      { type: 'cta', line: 'Nach Gefühl trainieren, in Zahlen loggen.', sub: GP },
    ],
  },
  {
    id: 'bls-verified', lang: 'de', title: 'Woher die Nährwerte kommen', audience: 'independent', category: 'education',
    format: 'question → source → demo', style: 'slate', tempo: 'steady', music: 'pulse',
    hooks: ['Woher kommen die Nährwerte in deiner App?', 'Wer hat diese Kalorien eigentlich gemessen?', '7.140 Lebensmittel. Alle nachgeprüft.'],
    scenes: [
      { type: 'hook', text: 'Woher kommen die Nährwerte in deiner App?', emphasis: 'Woher' },
      { type: 'statement', lines: ['Von irgendwem eingetippt?', 'Oder nachgemessen?'], emphasis: 'nachgemessen?', caption: 'Bei Nährwerten macht die Quelle den Unterschied.' },
      { type: 'counter', value: 7140, label: 'verifizierte Lebensmittel eingebaut', source: 'Nährwerte aus dem Bundeslebensmittelschlüssel (BLS)', caption: 'In ForgeForm stammen sie aus dem BLS.' },
      { type: 'phone', shot: 'trainee/search.png', focus: R.verifiedList, highlight: R.verifiedList, label: 'Verifiziert', caption: 'Erkennbar am Häkchen bei jedem Eintrag.' },
      { type: 'cta', line: 'Nährwerte, denen du trauen kannst.', sub: GP },
    ],
  },
  // ───────────── Produkt (30 %) ─────────────
  {
    id: 'checkin-autofill', lang: 'de', title: 'Der Check-in, der sich selbst ausfüllt', audience: 'trainers', category: 'product',
    format: 'premium SaaS reveal', style: 'ember', tempo: 'steady', music: 'pulse',
    hooks: ['Der Check-in deiner Kunden, schon ausgefüllt.', 'Schluss mit „Wie war deine Woche?“', 'Check-ins ohne Copy-Paste'],
    scenes: [
      { type: 'hook', text: 'Der Check-in deiner Kunden, schon ausgefüllt.', emphasis: 'schon', peek: 'console-desktop/client-sophie.png' },
      { type: 'desktop', shot: 'console-desktop/client-sophie.png', focus: R.checkinStats, label: 'Trainer Console', caption: 'Aus dem, was geloggt wurde. Nicht aus der Erinnerung.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.sessionsTile, caption: 'Einheiten: 4 von 4.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.kcalTile, caption: 'Kalorienschnitt gegen Ziel.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.proteinTile, caption: 'Tage im Ziel für dein Makro.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.weightTile, caption: 'Gewicht zur Vorwoche.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.answers, caption: 'Kunden beantworten nur deine Fragen.' },
      { type: 'cta', line: 'Eine Woche in Sekunden prüfen.', sub: TC },
    ],
  },
  {
    id: 'roster-at-a-glance', lang: 'de', title: 'Wer rutscht diese Woche ab?', audience: 'trainers', category: 'product',
    format: 'question → scan → find → act', style: 'slate', tempo: 'steady', music: 'pulse',
    hooks: ['Wer rutscht ab? Du siehst es in 3 Sekunden.', 'Einer dieser Kunden steigt bald aus.', 'Finde den Kunden, der dich braucht'],
    scenes: [
      { type: 'hook', text: 'Wer rutscht ab? Du siehst es in 3 Sekunden.', emphasis: 'rutscht' },
      { type: 'desktop', shot: 'console-desktop/dashboard.png', focus: R.roster, label: 'Deine Kunden', caption: 'Alle Kunden, mit der Trainingstreue dieser Woche.' },
      { type: 'zoom', shot: 'console-desktop/dashboard.png', focus: R.tomTile, caption: 'Tom: 35 %. Rot und mit Symbol, nicht nur Farbe.' },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomSessions, caption: 'Öffnen: was er diese Woche wirklich gemacht hat.' },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomWaiting, caption: 'Noch kein Check-in. Direkt hier anschreiben.' },
      { type: 'cta', line: 'Merk es, bevor sie abtauchen.', sub: TC },
    ],
  },
  {
    id: 'scan-to-log', lang: 'de', title: 'Vom Barcode zu den Makros in zwei Tipps', audience: 'independent', category: 'product',
    format: 'fast feature showcase', style: 'signal', tempo: 'punchy', music: 'drive',
    hooks: ['Essen eintragen in 2 Tipps.', 'Tippst du dein Essen noch ab?', 'Scannen. Fertig.'],
    scenes: [
      { type: 'hook', text: 'Essen eintragen in 2 Tipps.', emphasis: '2 Tipps.' },
      { type: 'phone', shot: 'trainee/scanner.png', tilt: true, caption: 'Tipp 1: Barcode scannen.' },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, caption: 'Kalorien und Makros stehen schon da.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, caption: 'Tipp 2: eintragen. Fertig.' },
      { type: 'macros', kcal: 2086, target: 2200, protein: 176, carbs: 232, fat: 40, label: 'Ein Tag im Demokonto', caption: 'Kalorien und Makros summieren sich mit.', duration: 3 },
      { type: 'phone', shot: 'trainee/search.png', focus: R.verifiedList, caption: 'Kein Barcode? 7.140 geprüfte Lebensmittel.' },
      { type: 'cta', line: 'Essen loggen in Sekunden.', sub: GP },
    ],
  },
  {
    id: 'session-review', lang: 'de', title: 'Jeder Satz, den dein Kunde gemacht hat', audience: 'trainers', category: 'product',
    format: 'claim → proof walkthrough', style: 'noir', tempo: 'steady', music: 'drive',
    hooks: ['„Ja, hab trainiert.“ Wirklich?', 'Sieh jeden Satz, den dein Kunde gemacht hat.', 'Vertrauen ist gut. Sätze sind besser.'],
    scenes: [
      { type: 'hook', text: '„Ja, hab trainiert.“ Wirklich?', emphasis: 'Wirklich?' },
      { type: 'desktop', shot: 'console-desktop/session-review.png', focus: R.history, label: 'Trainingsrückblick', caption: 'Jede Einheit: erledigt, übersprungen oder verpasst.' },
      { type: 'zoom', shot: 'console-desktop/session-review.png', focus: R.setTable, caption: 'Jeder Satz: Wiederholungen, Gewicht, RPE.' },
      { type: 'statement', lines: ['Keine Screenshots.', 'Kein „vertrau mir“.'], emphasis: 'vertrau', caption: 'Einmal geloggt. Ihr seht es beide.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.weightReps, label: 'App des Kunden', caption: 'Auf dem Handy geloggt, Satz für Satz.' },
      { type: 'cta', line: 'Coache die Sätze, nicht die Ausreden.', sub: TC },
    ],
  },
  {
    id: 'gym-walkthrough', lang: 'de', title: 'Ein ganzes Training in ForgeForm', audience: 'independent', category: 'product',
    format: 'actual app walkthrough', style: 'ember', tempo: 'steady', music: 'drive',
    hooks: ['Dein ganzes Training in einer App.', 'Planen, trainieren, tracken. 20 Sekunden.', 'Keine Notizen-App mehr im Gym'],
    scenes: [
      { type: 'hook', text: 'Dein ganzes Training in einer App.', emphasis: 'einer App.', peek: 'trainee/plan.png' },
      { type: 'phone', shot: 'trainee/plan.png', focus: R.calendar, label: 'Schritt 1', caption: 'Dein Split läuft als Zyklus. Heute: Oberkörper A.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.lastTime, label: 'Schritt 2', caption: 'Jeder Satz, mit den Werten vom letzten Mal.' },
      { type: 'phone', shot: 'trainee/library.png', label: 'Schritt 3', caption: '873 Übungen mit Anleitung. Oder deine eigenen.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressChart, label: 'Schritt 4', caption: 'Und dann siehst du, wie es sich summiert.' },
      { type: 'cta', line: 'Planen. Heben. Loggen.', sub: GP },
    ],
  },
  // ───────────── Alltagsprobleme (20 %) ─────────────
  {
    id: 'whatsapp-chaos', lang: 'de', title: 'Coachst du noch über WhatsApp?', audience: 'trainers', category: 'problem',
    format: 'before → after', style: 'noir', tempo: 'punchy', music: 'drive',
    hooks: ['Coachst du 20 Kunden noch über WhatsApp?', 'Dein Coaching-Business lebt in einem Gruppenchat.', 'Hochscrollen bis zum Wiegen von letzter Woche…'],
    scenes: [
      { type: 'hook', text: 'Coachst du 20 Kunden noch über WhatsApp?', emphasis: 'WhatsApp?' },
      { type: 'chaos', title: 'Sonntag, 21 Uhr:', messages: ['beine gemacht 💪', 'mittag vergessen einzutragen sorry', 'gewicht 84,2 oder 84,6 kp', 'können wir donnerstag schieben?', 'wie viele sätze nochmal?', 'foto vom abendessen 📷', 'was war mein ziel?', 'heute ausgelassen, morgen wieder'], caption: 'Training, Gewicht und Ausreden, alles in einem Chat.', duration: 4.2 },
      { type: 'compare', left: { title: 'Vorher', lines: ['Hochscrollen', 'In Tabelle kopieren', '„Wie war’s?“ fragen'] }, right: { title: 'Nachher', shot: 'console-mobile/dashboard.png', focus: R.mobileKpis }, caption: 'Ein Bildschirm. Alle Kunden. Diese Woche.', duration: 4.2 },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomWaiting, label: 'Chat bleibt', caption: 'Schreib direkt neben ihren Daten. Ende-zu-Ende-verschlüsselt.' },
      { type: 'cta', line: 'Hol deine Kunden aus dem Gruppenchat.', sub: TC },
    ],
  },
  {
    id: 'sunday-checkins-pov', lang: 'de', title: 'POV: Sonntagabend, Check-ins fällig', audience: 'trainers', category: 'problem',
    format: 'POV → relatable → solution', style: 'slate', tempo: 'steady', music: 'pulse',
    hooks: ['POV: Sonntagabend, die Check-ins sind fällig.', 'Coaches, wie lange dauern eure Check-ins?', 'Dein Wochenende ist kein Check-in-Büro'],
    scenes: [
      { type: 'hook', text: 'POV: Sonntagabend, die Check-ins sind fällig.', emphasis: 'Sonntagabend' },
      { type: 'statement', lines: ['Chat öffnen.', 'Zahlen suchen.', 'Rechnen. Mal 20.'], emphasis: '20.', caption: 'Jeder Kunde, einer nach dem anderen.', duration: 3.8 },
      { type: 'desktop', shot: 'console-desktop/check-ins.png', focus: R.checkinList, label: 'Check-in-Eingang', caption: 'Stattdessen: ein Eingang. Wer hat geschickt, wer ist fällig.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.sessionsTile, caption: 'Einen öffnen: die Zahlen der Woche sind schon da.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.answers, caption: 'Lesen, antworten, als geprüft markieren. Weiter.' },
      { type: 'cta', line: 'Hol dir deinen Sonntag zurück.', sub: TC },
    ],
  },
  {
    id: 'spreadsheet-coach', lang: 'de', title: 'Dein Trainingsplan hat 14 Tabellenblätter', audience: 'trainers', category: 'problem',
    format: 'pain → build once → assign many', style: 'paper', tempo: 'steady', music: 'pulse',
    hooks: ['Ein Programm in 12 Tabellen kopieren?', 'Deine Programme leben in 14 Tabellenblättern.', 'Einmal bauen. Allen zuweisen.'],
    scenes: [
      { type: 'hook', text: 'Ein Programm in 12 Tabellen kopieren?', emphasis: '12 Tabellen' },
      { type: 'list', title: 'Bei jedem neuen Kunden:', items: ['Tabelle duplizieren', 'Alle Blätter umbenennen', 'Link nochmal schicken'] },
      { type: 'desktop', shot: 'console-desktop/programmes.png', focus: R.programmeHeader, label: 'Programmbibliothek', caption: 'Ein Programm einmal bauen, in deiner Bibliothek.' },
      { type: 'zoom', shot: 'console-desktop/programmes.png', focus: R.assignButton, caption: 'Beliebigen Kunden zuweisen: jeder bekommt eine eigene Kopie.' },
      { type: 'phone', shot: 'trainee/plan.png', focus: R.calendar, label: 'App des Kunden', caption: 'Es landet im Kalender, bereit fürs Training.' },
      { type: 'cta', line: 'Einmal bauen. Alle coachen.', sub: TC },
    ],
  },
  // ───────────── Direkte Werbung (10 %) ─────────────
  {
    id: 'two-ways-to-train', lang: 'de', title: 'Mit Coach oder allein: dieselbe App', audience: 'both', category: 'promo',
    format: 'brand awareness, split screen', style: 'signal', tempo: 'steady', music: 'drive',
    hooks: ['Zwei Arten zu trainieren. Eine App.', 'Mit Coach? Oder allein?', 'Mit oder ohne Coach, dieselbe App'],
    scenes: [
      { type: 'hook', text: 'Zwei Arten zu trainieren. Eine App.', emphasis: 'Eine App.' },
      { type: 'split', left: { label: 'Allein', shot: 'trainee/plan.png' }, right: { label: 'Als Coach', shot: 'console-mobile/dashboard.png' }, caption: 'Selbst planen und tracken. Oder Kunden coachen.', duration: 4 },
      { type: 'phone', shot: 'client/profile.png', focus: R.yourCoach, highlight: R.yourCoach, label: 'Du hast einen Coach?', caption: 'Mit Code beitreten. Dein Coach sieht, was du loggst.' },
      { type: 'phone', shot: 'console-mobile/client-sophie.png', focus: R.mobileCheckin, label: 'Du bist der Coach?', caption: 'Die Woche deiner Kunden, am Handy oder Desktop.' },
      { type: 'statement', lines: ['Ihre App loggt.', 'Deine Console zeigt.'], emphasis: 'zeigt.', caption: 'Dieselben Daten, auf beiden Seiten.' },
      { type: 'cta', line: 'Dieselbe App. Dieselben Daten.', sub: GP },
    ],
  },
  {
    id: 'one-app-everything', lang: 'de', title: 'Alles rund ums Training, eine App', audience: 'both', category: 'promo',
    format: 'fast montage', style: 'noir', tempo: 'punchy', music: 'drive',
    hooks: ['Training. Essen. Gewicht. Coach. Eine App.', 'Lösch 4 Apps. Behalte eine.', 'Alles, was du trackst, an einem Ort'],
    scenes: [
      { type: 'hook', text: 'Training. Essen. Gewicht. Coach. Eine App.', emphasis: 'Eine App.' },
      { type: 'montage', shots: [
        { shot: 'trainee/plan.png', label: 'Planen' }, { shot: 'trainee/workout.png', label: 'Heben' },
        { shot: 'trainee/scanner.png', label: 'Scannen' }, { shot: 'trainee/diary.png', label: 'Essen' },
        { shot: 'trainee/weight.png', label: 'Wiegen' }, { shot: 'trainee/progress.png', label: 'Fortschritt' },
        { shot: 'console-desktop/dashboard.png', label: 'Coachen' },
      ], duration: 9.1 },
      { type: 'statement', lines: ['Auf Deutsch und Englisch.', 'Handy oder Browser.'], emphasis: 'Browser.', caption: 'Android oder die Web-App.', duration: 3.4 },
      { type: 'cta', line: 'Alles, was du trackst. Ein Ort.', sub: GP },
    ],
  },
];
