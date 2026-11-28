import { R } from './regions';
import type { VideoConfig } from './types';
import { VIDEOS_DE } from './videos.de';

// The rendered set. Every concept, rendered or not, is written up in
// docs/marketing/video-concepts.md under the same id; the reasoning lives there,
// the edit lives here. Numbers on screen come from the captured app (seeded demo
// accounts, labelled as such) or from a study named on screen.
// English: the secondary set. The German set (videos.de.ts) is the primary one.
const VIDEOS_EN: VideoConfig[] = [
  // ───────────── Education (40%) ─────────────
  {
    id: 'protein-math', lang: 'en', title: 'How much protein do you actually need?', audience: 'independent', category: 'education',
    format: 'question → number → worked example → app', style: 'blueprint', tempo: 'calm', music: 'glow',
    hooks: ['How much protein do you actually need?', 'You probably don’t need 2 g per pound.', 'The protein number most lifters get wrong'],
    scenes: [
      { type: 'hook', text: 'How much protein do you actually need?', emphasis: 'actually', sub: 'One number from 49 studies.' },
      { type: 'counter', value: 1.6, decimals: 1, suffix: ' g/kg', label: 'per kg of body weight, per day', source: 'Morton et al., Br J Sports Med 2018 · 49 trials, 1,863 people', caption: 'Above this, extra protein added no extra muscle in the studies.' },
      { type: 'statement', lines: ['70 kg person', '× 1.6', '≈ 112 g a day'], emphasis: '112', caption: 'Weigh 70 kg? Aim for about 112 g.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, label: 'Your day, tracked', caption: 'Every meal adds to the day’s protein, live.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressTiles, caption: 'And your 7-day average shows if you really hit it.' },
      { type: 'cta', line: 'Track protein without the maths.', sub: 'Free on Google Play' },
    ],
  },
  {
    id: 'calorie-guess', lang: 'en', title: 'You’re probably eating more than you think', audience: 'independent', category: 'education',
    format: 'surprising fact → why → fix', style: 'noir', tempo: 'steady', music: 'pulse',
    hooks: ['Guessing your calories? You’re probably off.', 'This 150 g yoghurt is how many calories?', 'Even careful dieters miss by this much'],
    scenes: [
      { type: 'hook', text: 'Guessing your calories? You’re probably off.', emphasis: 'off.', sub: 'Even people who try hard.' },
      { type: 'counter', value: 47, suffix: '%', label: 'more food eaten than reported, in one diet-resistant group', source: 'Lichtman et al., NEJM 1992 (n = 10)', caption: 'Memory is generous. Labels aren’t.' },
      { type: 'phone', shot: 'trainee/scanner.png', label: 'Scan the barcode', caption: 'So don’t guess. Scan it.' },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, highlight: R.nutritionInfo, caption: '150 g of skyr: 96 kcal, 15 g protein. Exact.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, caption: 'Then it’s in today’s total. No maths.' },
      { type: 'cta', line: 'Stop guessing. Start scanning.', sub: 'Free on Google Play' },
    ],
  },
  {
    id: 'three-tracking-mistakes', lang: 'en', title: '3 mistakes that make calorie tracking useless', audience: 'independent', category: 'education',
    format: 'numbered list with demo per item', style: 'paper', tempo: 'steady', music: 'pulse',
    hooks: ['3 mistakes that make calorie tracking useless', 'Tracking calories but nothing changes?', 'Mistake #3 is the one everyone makes'],
    scenes: [
      { type: 'hook', text: '3 mistakes that make calorie tracking useless', emphasis: 'useless', peek: 'trainee/diary.png' },
      { type: 'list', title: 'Stop doing these:', items: ['Eyeballing portions', 'Skipping the snacks', 'Judging one day at a time'] },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, label: 'Fix #1', caption: 'Scan or weigh. A portion stores its own grams.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, label: 'Fix #2', caption: 'Snacks get their own meal, with their own total.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressTiles, highlight: R.progressTiles, label: 'Fix #3', caption: 'Look at the week: average and days on target.' },
      { type: 'cta', line: 'Track the week, not the day.', sub: 'Free on Google Play' },
    ],
  },
  {
    id: 'scale-panic', lang: 'en', title: 'One heavy morning isn’t fat gain', audience: 'independent', category: 'education',
    format: 'myth → reality → demo', style: 'slate', tempo: 'calm', music: 'glow',
    hooks: ['Up 0.5 kg overnight? Read this first.', 'The scale lied to you this morning.', 'Why your weight jumps for no reason'],
    scenes: [
      { type: 'hook', text: 'Up half a kilo overnight? Read this first.', emphasis: 'overnight?' },
      { type: 'statement', lines: ['Water, salt, food in your gut.', 'Your weight moves every day.'], emphasis: 'every', caption: 'Day-to-day weight swings are normal.' },
      { type: 'statement', lines: ['One weigh-in is noise.', 'The trend is the signal.'], emphasis: 'trend', caption: 'So judge the line, not the dot.' },
      { type: 'phone', shot: 'trainee/weight.png', focus: R.weightChart, label: 'Weight trend', caption: 'Bumps up, still down over eight weeks. (Demo data.)' },
      { type: 'cta', line: 'See the trend, not the panic.', sub: 'Free on Google Play' },
    ],
  },
  {
    id: 'progressive-overload', lang: 'en', title: 'Why you’re not getting stronger', audience: 'independent', category: 'education',
    format: 'problem → principle → demo', style: 'ember', tempo: 'steady', music: 'drive',
    hooks: ['Why you’re not getting stronger', 'Same weights as last month?', 'What did you bench last Tuesday?'],
    scenes: [
      { type: 'hook', text: 'What did you bench last Tuesday?', emphasis: 'last Tuesday?', sub: 'If you don’t know, that’s the problem.' },
      { type: 'statement', lines: ['Stronger = a bit more', 'than last time.'], emphasis: 'more', caption: 'More weight or more reps.' },
      { type: 'statement', lines: ['You can’t beat a number', 'you didn’t write down.'], emphasis: 'didn’t', caption: 'Memory says “about the same”.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.lastTime, highlight: R.lastTime, label: 'Last time', caption: 'Last session sits right above the set: 80 kg × 8.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.weightReps, caption: 'So today you load 82.5. That’s the whole trick.' },
      { type: 'cta', line: 'Beat last time, every time.', sub: 'Free on Google Play' },
    ],
  },
  {
    id: 'rest-day-calories', lang: 'en', title: 'Rest days: same calories or fewer?', audience: 'trainers', category: 'education',
    format: 'coach question → option → how it looks', style: 'blueprint', tempo: 'calm', music: 'glow',
    hooks: ['Coaches: same calories on rest days?', 'Should clients eat less on rest days?', 'One target or two?'],
    scenes: [
      { type: 'hook', text: 'Coaches: same calories on rest days?', emphasis: 'rest days?', sub: 'Some of you set two targets.' },
      { type: 'statement', lines: ['Training days: more fuel.', 'Rest days: a little less.'], emphasis: 'less.', caption: 'A common way to keep the weekly average on plan.' },
      { type: 'zoom', shot: 'console-desktop/nutrition.png', focus: R.targets, label: 'Trainer Console', caption: 'Set both: 1,850 kcal training, 1,600 rest. (Demo client.)' },
      { type: 'zoom', shot: 'console-desktop/nutrition.png', focus: R.ring, caption: 'The client’s app picks the right one for the day.' },
      { type: 'cta', line: 'Targets that follow the training plan.', sub: 'Trainer Console · app.forgeform.de' },
    ],
  },
  {
    id: 'rpe-explained', lang: 'en', title: 'What RPE 8 actually means', audience: 'both', category: 'education',
    format: 'definition → scale → where it shows up', style: 'paper', tempo: 'calm', music: 'glow',
    hooks: ['What does RPE 8 actually mean?', 'Your coach says “RPE 8”. Here’s what that is.', 'The number that makes sets honest'],
    scenes: [
      { type: 'hook', text: 'What does RPE 8 actually mean?', emphasis: 'RPE 8' },
      { type: 'statement', lines: ['RPE = how hard', 'the set felt.'], emphasis: 'felt.', caption: 'Rate of Perceived Exertion, on a 6–10 scale.' },
      { type: 'list', title: 'Reps left in the tank:', items: ['RPE 10 → none', 'RPE 9 → one more', 'RPE 8 → two more'] },
      { type: 'zoom', shot: 'console-desktop/session-review.png', focus: R.setTable, label: 'Trainer Console', caption: 'Log it per set, and your coach sees it. (Demo client.)' },
      { type: 'cta', line: 'Train by feel, logged by numbers.', sub: 'Free on Google Play' },
    ],
  },
  // ───────────── Product demos (30%) ─────────────
  {
    id: 'checkin-autofill', lang: 'en', title: 'The check-in that fills itself in', audience: 'trainers', category: 'product',
    format: 'premium SaaS reveal', style: 'ember', tempo: 'steady', music: 'pulse',
    hooks: ['Your client’s check-in, already filled in.', 'Stop asking clients “how was your week?”', 'Check-ins without the copy-paste'],
    scenes: [
      { type: 'hook', text: 'Your client’s check-in, already filled in.', emphasis: 'already', peek: 'console-desktop/client-sophie.png' },
      { type: 'desktop', shot: 'console-desktop/client-sophie.png', focus: R.checkinStats, label: 'Trainer Console', caption: 'From what they logged, not what they remember.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.sessionsTile, caption: 'Sessions done: 4 of 4.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.kcalTile, caption: 'Average calories vs. target.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.proteinTile, caption: 'Days on target for the macro you chose.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.weightTile, caption: 'Weight vs. last week.', duration: 1.9 },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.answers, caption: 'They only answer your questions.' },
      { type: 'cta', line: 'Review a week in seconds.', sub: 'Trainer Console · app.forgeform.de' },
    ],
  },
  {
    id: 'roster-at-a-glance', lang: 'en', title: 'Who’s slipping this week?', audience: 'trainers', category: 'product',
    format: 'question → scan → find → act', style: 'slate', tempo: 'steady', music: 'pulse',
    hooks: ['Which client is slipping? You’d know in 3 seconds.', 'One of these clients is about to quit.', 'Spot the client who needs you'],
    scenes: [
      { type: 'hook', text: 'Which client is slipping? Find out in 3 seconds.', emphasis: 'slipping?' },
      { type: 'desktop', shot: 'console-desktop/dashboard.png', focus: R.roster, label: 'Your roster', caption: 'Every client, with this week’s adherence.' },
      { type: 'zoom', shot: 'console-desktop/dashboard.png', focus: R.tomTile, caption: 'Tom: 35%. Red, with an icon, not just a colour.' },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomSessions, caption: 'Open him: what he actually did this week.' },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomWaiting, caption: 'No check-in yet. Message him from here.' },
      { type: 'cta', line: 'Catch them before they ghost.', sub: 'Trainer Console · app.forgeform.de' },
    ],
  },
  {
    id: 'scan-to-log', lang: 'en', title: 'Barcode to macros in two taps', audience: 'independent', category: 'product',
    format: 'fast feature showcase', style: 'signal', tempo: 'punchy', music: 'drive',
    hooks: ['Logging food in 2 taps.', 'Still typing in your food?', 'Point. Scan. Done.'],
    scenes: [
      { type: 'hook', text: 'Logging food in 2 taps.', emphasis: '2 taps.' },
      { type: 'phone', shot: 'trainee/scanner.png', tilt: true, caption: 'Tap 1: scan the barcode.' },
      { type: 'phone', shot: 'trainee/scanned.png', focus: R.nutritionInfo, caption: 'Calories and macros, filled in.' },
      { type: 'phone', shot: 'trainee/diary.png', focus: R.diarySummary, caption: 'Tap 2: add to log. Done.' },
      { type: 'macros', kcal: 2086, target: 2200, protein: 176, carbs: 232, fat: 40, label: 'One day in the demo account', caption: 'Calories and macros add up as you go.', duration: 3 },
      { type: 'phone', shot: 'trainee/search.png', focus: R.verifiedList, caption: 'No barcode? 7,140 verified foods built in.' },
      { type: 'cta', line: 'Food logging that takes seconds.', sub: 'Free on Google Play' },
    ],
  },
  {
    id: 'session-review', lang: 'en', title: 'Every set your client lifted', audience: 'trainers', category: 'product',
    format: 'claim → proof walkthrough', style: 'noir', tempo: 'steady', music: 'drive',
    hooks: ['“Yeah I did the workout.” Did they?', 'See every set your client actually lifted.', 'Trust, but check the sets'],
    scenes: [
      { type: 'hook', text: '“Yeah, I did the workout.” Did they?', emphasis: 'Did they?' },
      { type: 'desktop', shot: 'console-desktop/session-review.png', focus: R.history, label: 'Session Review', caption: 'Every session: done, skipped or missed.' },
      { type: 'zoom', shot: 'console-desktop/session-review.png', focus: R.setTable, caption: 'Every set: reps, weight, RPE.' },
      { type: 'statement', lines: ['No screenshots.', 'No “trust me”.'], emphasis: 'trust', caption: 'They log it once. You both see it.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.weightReps, label: 'Client’s app', caption: 'Logged on their phone, set by set.' },
      { type: 'cta', line: 'Coach the sets, not the excuses.', sub: 'Trainer Console · app.forgeform.de' },
    ],
  },
  {
    id: 'gym-walkthrough', lang: 'en', title: 'A full gym session in ForgeForm', audience: 'independent', category: 'product',
    format: 'actual app walkthrough', style: 'ember', tempo: 'steady', music: 'drive',
    hooks: ['Here’s my whole gym session in one app.', 'Plan, lift, track. 20 seconds.', 'No more notes app at the gym'],
    scenes: [
      { type: 'hook', text: 'Your whole gym session in one app.', emphasis: 'one app.', peek: 'trainee/plan.png' },
      { type: 'phone', shot: 'trainee/plan.png', focus: R.calendar, label: 'Step 1', caption: 'Your split runs as a cycle. Today: Upper A.' },
      { type: 'phone', shot: 'trainee/workout.png', focus: R.lastTime, label: 'Step 2', caption: 'Every set, with last time’s numbers on top.' },
      { type: 'phone', shot: 'trainee/library.png', label: 'Step 3', caption: '873 exercises with instructions. Or add your own.' },
      { type: 'phone', shot: 'trainee/progress.png', focus: R.progressChart, label: 'Step 4', caption: 'Then watch it add up.' },
      { type: 'cta', line: 'Plan it. Lift it. Log it.', sub: 'Free on Google Play' },
    ],
  },
  // ───────────── Relatable problems (20%) ─────────────
  {
    id: 'whatsapp-chaos', lang: 'en', title: 'Still coaching through WhatsApp?', audience: 'trainers', category: 'problem',
    format: 'before → after', style: 'noir', tempo: 'punchy', music: 'drive',
    hooks: ['Still coaching 20 clients through WhatsApp?', 'Your coaching business lives in a group chat.', 'Scroll up to find last week’s weigh-in…'],
    scenes: [
      { type: 'hook', text: 'Still coaching 20 clients through WhatsApp?', emphasis: 'WhatsApp?' },
      { type: 'chaos', title: 'Sunday, 9 pm:', messages: ['did legs 💪', 'forgot to log lunch sorry', 'weight 84.2 or 84.6 idk', 'can we move thursday?', 'how many sets again?', 'pic of my dinner 📷', 'what was my target?', 'skipped today, back tmrw'], caption: 'Workouts, weights and excuses, all in one thread.', duration: 4.2 },
      { type: 'compare', left: { title: 'Before', lines: ['Scroll for last week', 'Copy into a sheet', 'Ask “how was it?”'] }, right: { title: 'After', shot: 'console-mobile/dashboard.png', focus: R.mobileKpis }, caption: 'One screen. Every client. This week.', duration: 4.2 },
      { type: 'zoom', shot: 'console-desktop/client-tom.png', focus: R.tomWaiting, label: 'Chat stays', caption: 'Message them next to their data. End-to-end encrypted.' },
      { type: 'cta', line: 'Move your clients out of the group chat.', sub: 'Trainer Console · app.forgeform.de' },
    ],
  },
  {
    id: 'sunday-checkins-pov', lang: 'en', title: 'POV: Sunday night check-ins', audience: 'trainers', category: 'problem',
    format: 'POV → relatable → solution', style: 'slate', tempo: 'steady', music: 'pulse',
    hooks: ['POV: it’s Sunday night and check-ins are due.', 'Coaches, how long do your check-ins take?', 'Your weekend shouldn’t be check-in admin'],
    scenes: [
      { type: 'hook', text: 'POV: it’s Sunday night and check-ins are due.', emphasis: 'Sunday night' },
      { type: 'statement', lines: ['Open chat.', 'Find the numbers.', 'Do the maths. Repeat ×20.'], emphasis: '×20.', caption: 'Every client, one by one.', duration: 3.8 },
      { type: 'desktop', shot: 'console-desktop/check-ins.png', focus: R.checkinList, label: 'Check-ins inbox', caption: 'Instead: one inbox. Who sent, who’s due.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.sessionsTile, caption: 'Open one: the week’s numbers are already there.' },
      { type: 'zoom', shot: 'console-desktop/client-sophie.png', focus: R.answers, caption: 'Read, reply, mark reviewed. Next.' },
      { type: 'cta', line: 'Get your Sunday back.', sub: 'Trainer Console · app.forgeform.de' },
    ],
  },
  {
    id: 'spreadsheet-coach', lang: 'en', title: 'Your programme spreadsheet has 14 tabs', audience: 'trainers', category: 'problem',
    format: 'pain → build once → assign many', style: 'paper', tempo: 'steady', music: 'pulse',
    hooks: ['Copying the same programme into 12 spreadsheets?', 'Your programmes live in 14 tabs.', 'Build it once. Assign it to everyone.'],
    scenes: [
      { type: 'hook', text: 'Copying one programme into 12 spreadsheets?', emphasis: '12 spreadsheets?' },
      { type: 'list', title: 'Every new client:', items: ['Duplicate the sheet', 'Rename every tab', 'Send the link, again'] },
      { type: 'desktop', shot: 'console-desktop/programmes.png', focus: R.programmeHeader, label: 'Programme library', caption: 'Build a programme once, in your library.' },
      { type: 'zoom', shot: 'console-desktop/programmes.png', focus: R.assignButton, caption: 'Assign it to any client: they each get their own copy.' },
      { type: 'phone', shot: 'trainee/plan.png', focus: R.calendar, label: 'Client’s app', caption: 'It lands in their calendar, ready to train.' },
      { type: 'cta', line: 'Build once. Coach everyone.', sub: 'Trainer Console · app.forgeform.de' },
    ],
  },
  // ───────────── Direct promotion (10%) ─────────────
  {
    id: 'two-ways-to-train', lang: 'en', title: 'Coach or train solo: same app', audience: 'both', category: 'promo',
    format: 'brand awareness, split screen', style: 'signal', tempo: 'steady', music: 'drive',
    hooks: ['Two ways to train. One app.', 'Got a coach? Or going solo?', 'Coach or no coach, same app'],
    scenes: [
      { type: 'hook', text: 'Two ways to train. One app.', emphasis: 'One app.' },
      { type: 'split', left: { label: 'Training solo', shot: 'trainee/plan.png' }, right: { label: 'Coaching', shot: 'console-mobile/dashboard.png' }, caption: 'Plan, log and track yourself. Or coach a whole roster.', duration: 4 },
      { type: 'phone', shot: 'client/profile.png', focus: R.yourCoach, highlight: R.yourCoach, label: 'Got a coach?', caption: 'Join them with a code. They see what you log.' },
      { type: 'phone', shot: 'console-mobile/client-sophie.png', focus: R.mobileCheckin, label: 'Are you the coach?', caption: 'Your clients’ week, on your phone or desktop.' },
      { type: 'statement', lines: ['Their app logs it.', 'Your console shows it.'], emphasis: 'shows', caption: 'Same data, both sides.' },
      { type: 'cta', line: 'Same app. Same data. Your call.', sub: 'Free on Google Play' },
    ],
  },
  {
    id: 'one-app-everything', lang: 'en', title: 'Everything fitness, one app', audience: 'both', category: 'promo',
    format: 'fast montage', style: 'noir', tempo: 'punchy', music: 'drive',
    hooks: ['Workouts. Food. Weight. Coach. One app.', 'Delete 4 apps. Keep one.', 'Everything you track, in one place'],
    scenes: [
      { type: 'hook', text: 'Workouts. Food. Weight. Coach. One app.', emphasis: 'One app.' },
      { type: 'montage', shots: [
        { shot: 'trainee/plan.png', label: 'Plan' }, { shot: 'trainee/workout.png', label: 'Lift' },
        { shot: 'trainee/scanner.png', label: 'Scan' }, { shot: 'trainee/diary.png', label: 'Eat' },
        { shot: 'trainee/weight.png', label: 'Weigh' }, { shot: 'trainee/progress.png', label: 'Progress' },
        { shot: 'console-desktop/dashboard.png', label: 'Coach' },
      ], duration: 9.1 },
      { type: 'statement', lines: ['English or German.', 'Phone or browser.'], emphasis: 'browser.', caption: 'Android, or the web app.', duration: 3.4 },
      { type: 'cta', line: 'Everything you track. One place.', sub: 'Free on Google Play' },
    ],
  },
];

export const VIDEOS: VideoConfig[] = [...VIDEOS_DE, ...VIDEOS_EN];
