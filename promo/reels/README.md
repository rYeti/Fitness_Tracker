# ForgeForm reels

Seventeen short vertical videos (1080 × 1920, 8–15 s, silent, text on screen), each in German and English, built with [Remotion](https://www.remotion.dev) from **real screenshots of the app**. Fourteen are for trainers and three for gym-goers. The research behind them is in two reports: [`ForgeForm promotion for trainers and users`](../../reports/ForgeForm%20promotion%20for%20trainers%20and%20users.md) (channels, law, a 90-day plan) and [`Effective fitness app reels for PTs`](../../reports/Effective%20fitness%20app%20reels%20for%20PTs.md) (which reel formats work and how to build them).

| Reel | Audience | Hook | What it shows |
|---|---|---|---|
| `Coach-SundayCheckins` | Trainers | "Sunday, 9 pm. Still reading check-ins one by one?" | Pre-filled weekly check-in → note and *Mark reviewed* → roster with "2 to review" |
| `Coach-DidTheyTrain` | Trainers | "Client: 'Trained 4 times!' Did they?" | Session Review set table (weight, reps, RPE) → adherence and weight trend |
| `Coach-BuildOnce` | Trainers | "Writing the same plan for every client?" | Programme library → *Assign to clients* → chat |
| `Coach-OneScreen` | Trainers | WhatsApp / Spreadsheets / Their tracking app / Your notes, crossed out | Dashboard KPIs → nutrition with rest-day targets → Session Review |
| `Gym-NotesApp` | Gym-goers | "Still logging sets in your Notes app?" | "Last time" during a set → plan calendar → 870+ built-in exercises |
| `Gym-ScanIt` | Gym-goers | "Scan it. Logged." | Barcode scanner → macros → food diary |
| `Gym-WithACoach` | Clients of a coach | "Training with a coach? Stop sending screenshots." | Logging a set → the coach's Session Review → targets set by the coach |

The second round, for personal trainers, uses the formats the PT research found evidence for:

| Reel | Format | Hook | What it shows |
|---|---|---|---|
| `PT-FilledItself` | The feature is the hook (8 s) | "This check-in filled itself in." | The pre-filled check-in from frame 0 → the note and *Mark reviewed* |
| `PT-AteClean` | Claim, then the data | Client: "Ate clean all week!" | The food diary against the coach's targets → adjusting targets, with rest days |
| `PT-QuietClient` | Pain point | "Clients don't just quit. They go quiet first." | Marco at 25 % adherence on the roster → the coach checks in the same day |
| `PT-DayInCoaching` | Day in the life, with time chips | "Online coach: a day in 15 seconds." | 07:30 roster, 12:15 chat, 18:00 session review, 21:00 check-ins already filled in |
| `PT-BothSides` | Client's view and coach's view | "They log a set. You see it." | Client's app over the coach's console, both ways (sets up, targets down) |

The third round covers the angles a trainer weighs before switching that the first two left open:

| Reel | Angle | Hook | What it shows |
|---|---|---|---|
| `PT-Privacy` | Health data | "Your clients' health data. Who sees it?" | The client's consent step, in the app's own words → what's built in (encrypted chat, access only while they're a client, leave any time, encrypted on the phone) |
| `PT-ProIncluded` | Value for clients | "On every paid plan: every client gets Pro." | Progress charts → what else Pro gives a client |
| `PT-NoRisk` | Risk of trying | "Try it with real clients." | Free for 3, no card, nobody removed over the limit, nothing deleted when a plan ends → the Invite button |
| `PT-YourQuestions` | Custom check-ins | "Your check-in. Your questions." | Four questions with their answer types → answers arriving with the numbers |
| `PT-ClientsUseIt` | Will clients use it? | "A coaching app only works if clients use it." | Last time during a set → barcode scanning → the coach's targets in the client's app |

Every claim in these maps to a rule in the code or docs: the consent text is copied from `intl_en.arb`/`intl_de.arb` (`CONSENT` in `reels.ts`, to be kept in step with the app), the licensing lines from `docs/trainer-licensing.md`, the Pro list from `PaywallScreen._features()`. `PT-Privacy` says nothing about where data is stored. The API runs in Frankfurt, but the database host isn't recorded anywhere in the repo (`docs/legal-compliance-eu-de.md` §3), and "your data stays in the EU" would be a claim the code can't back. Once the host is confirmed, it is the strongest line to add.

## Running it

```bash
npm install
```

```bash
npm run dev
```

`npm run dev` copies the screenshots, fonts and icon into `public/` and opens Remotion Studio, where every reel sits in a *Trainers* or *Trainees* folder as `<Reel>-DE` and `<Reel>-EN`.

```bash
npm run render
```

That renders every reel to `out/<id>.mp4`. `npm run render -- Gym-ScanIt` renders only the ids containing that text. In an environment that can't download Remotion's own browser, point it at an installed Chromium with `REMOTION_BROWSER=/path/to/chrome`.

## Native set: for the Reels audience, not the ad audience

The reels above read as software marketing: a brand mark, framed screenshots with drop shadows, a logo end card with a button. That fits a paid placement, where a viewer expects an ad. An organic post from a founder account needs to look like what people on Reels post themselves. The seven `Native-*` reels (`src/native.tsx`, scripts in `src/nativeReels.ts`) change the form, not the claims:

- **The screen fills the frame**, like a screen recording. A desktop screenshot is shown as a full-height strip (which reads like the console on a phone) or as a full-width crop over a blurred copy of itself.
- **Every beat shows something sharp.** The first version put the set-up captions ("my client: …") over a blurred, darkened screen, and on a phone that reads as a missing frame. A client's message is now a chat thread drawn in the console's own chat style (`ChatThread`), and the Notes-app opener is a plain note (`Note`), so the thing the caption talks about is on screen.
- **Captions use the platforms' own style**: a white box per line, black bold text, casual and mostly lower case. No emoji: on a coach's account they read as a brand trying to sound casual.
- **Taps show as a ripple**, beats change by **hard cut**, and a reel lasts 6–11 s.
- **No logo card.** The app is named in the last caption ("the app's called ForgeForm, free for 3 clients"), the way a creator names a tool.
- **Meme and POV formats**: "POV: sunday 9pm and 14 check-ins are still open", "my client: 'ate clean all week' / their food diary:", "things i stopped doing as an online coach", "my client logs a set… and it's on my screen".

| Reel | Format |
|---|---|
| `Native-Sunday` | POV: Sunday-night check-ins → they fill themselves in → reviewed |
| `Native-AteClean` | the client's message in the chat → her food diary → new rest-day target |
| `Native-GreatWeek` | "This week was great!" in the chat → the roster says 25 %, last log on the 3rd → the coach's reply in the same thread |
| `Native-StoppedDoing` | "things i stopped doing as an online coach", four items over four screens |
| `Native-BothScreens` | client logs a set → it's on my screen; I change her target → her app shows it |
| `Native-NotesApp` | a Notes-style set log → the app shows last time |
| `Native-Scan` | scan → check → logged |

Post the `Native-*` cuts on the founder account and keep the ad set for paid tests. Add a sound in the app when posting; a native reel without one looks unfinished.

## How it's built

There are three files that matter:

- **`src/reels.ts`**: the scripts. Each reel is a list of scenes (`hook`, `shot`, `cta`) with German and English copy side by side. **All editing of words and timing happens here.**
- **`src/scenes.tsx`**: the scene components (`hook`, `shot`, `chat`, `stack`, `cta`) and the background. `chat` is a neutral message thread in ForgeForm's own colours (never a messenger's look); `stack` puts two screenshot crops above each other with an arrow, for "they do this, you see that"; `list` lands short statements one by one (ticks, or numbers with a tag such as "1–5"); `consent` draws the client's join step from the app's own strings; a `shot` can carry a time chip (`stamp`), and a `cta` can replace its footnote (`foot`) when the default line would mislead, as "Free for 3 clients" would at the end of a reel about Pro.
- **`src/Reel.tsx`**: plays a reel's scenes in a `TransitionSeries`, with a slide between scenes and a fade into the end card.

### Why screenshots and not screen recordings

An earlier attempt screen-recorded the console in a browser. It kept running into the same wall: the console is a wide desktop page, and any 9:16 cut of it either shrinks the text until it can't be read or crops away the part that matters. The screenshots in `website/assets/shots/` and `store/screenshots/out/` were already taken from a seeded demo account, at 2× resolution, in both languages and both themes. A screenshot can be panned and zoomed exactly, so each scene shows only the region it talks about. Re-running the capture scripts (`website/tools/`, `store/screenshots/`) changes the reels on their next render, and nobody has to record anything again. That is also why `public/` is generated by `scripts/copy-assets.mjs` and ignored by git: the repo keeps one copy of each image.

### The camera

A `shot` scene has a `card` (the on-screen frame, in pixels) and up to three rectangles, given as fractions of the screenshot (`[x, y, w, h]`):

- `from`: what the camera shows when the scene starts (default: the whole image);
- `to`: what it shows when it stops;
- `mark`: the region the orange ring is drawn around.

`camera()` in `scenes.tsx` turns a rectangle into a scale and offset with three rules, applied in this order:

1. **Keep the whole rectangle in view** (`min(cardW / rectW, cardH / rectH)`), so a marked button is never cropped.
2. **Never show an empty edge.** The scale is raised to at least what fills the card, and the offset is clamped inside the image. On a tall card this rule usually wins for a wide desktop screenshot, which is why the desktop cards are wider than they are tall.
3. **Never zoom past 1.3×**, because the captures are 2× and anything beyond that is visibly soft.

The camera finishes its move at `markAt`, and the ring appears only then. The first version moved the camera for the whole scene and drew the ring part-way through. The ring was then drawn around a region the camera hadn't reached yet, and was cut off by the card's edge. Nothing errors when that happens. It only shows in a rendered frame, which is why the rectangles were measured on a grid laid over each screenshot and checked against rendered stills.

### Three mistakes the compiler couldn't see

- **A font name with a space.** The body font was first registered as `Exo 2`. In CSS, `font-family: Exo 2` is invalid without quotes, because `2` isn't an identifier, so every caption silently fell back to a serif. It is now registered as `Exo2`. Headings in Montserrat looked fine the whole time, which is what made the fallback easy to miss.
- **Claiming a Pro feature as free.** The first `Gym-NotesApp` ended on the Progress screen. Its charts are Pro (`PaywallScreen._features()`, `store/LISTING.md`), and the reel's end card says "Free on Google Play". That scene now shows the exercise library, which is free. Before a new reel shows a screen, check that screen against the paywall list; if it is Pro, the reel has to say so.
- **German is longer.** "Als geprüft markieren" is wider than "Mark reviewed", so a ring measured on the English capture cut through the German button. Rings are measured on the English capture and checked in German.

### Safe area

Reels, TikTok and Shorts draw their own interface over the video: the account bar at the top, the caption and username at the bottom and the like/comment column on the right. No platform publishes organic safe zones, so `SAFE` in `scenes.tsx` takes the largest of the margins read from their ad templates: **288 px at the top and 672 px at the bottom**. The right margin is 160 px, which keeps clear of Reels' button column. Shorts reserves 192 px there, but the titles are left-aligned and seldom reach that far. Every caption, the brand mark and the time chip sit inside that box, and every ring is placed so the camera brings it into the box. Screenshots may run on into the bottom band, because a covered strip of screenshot loses nothing. The first round put a caption line at y ≈ 1700, under the bottom band, where it would have been covered by the post's own caption text. Nothing in a rendered frame shows that, because it has no platform overlay, so check a new reel by drawing the box over its stills.

### The brand by second three

Google's ABCD guidance says to show the brand in the first five seconds. The first round named ForgeForm only on the end card, 12–15 s in, after most viewers have left (the average Reel is watched for about 8.5 s). Every caption now starts with a small ForgeForm mark, so the name is on screen from the first screenshot, at about 2.5 s.

## Rules for new reels

- **Every claim maps to shipped behaviour** (`PRODUCT.md`, principle 1). No invented users, numbers, testimonials or time-saved figures. A "saves you X minutes" line needs a measurement first.
- **No weight-loss promises and no before/after bodies.** German health-advertising law (HWG) has been applied to exactly that on Reels. Progress photos are a feature to show, never a result to promise.
- **The product is on screen by second three.** The hook states the problem in the first frame; the first screenshot follows within about 2.5 s.
- **Text sizes**: hook 96 px, captions 84 px, supporting lines 44 px. A caption line holds about 17 characters at 84 px; German needs its own wording to fit, never a smaller font. All text stays inside `SAFE` (see "Safe area").
- **Colours** come from `src/theme.ts`, mirrored from the app's design tokens. White text sits on `orangeFill` (`#B24B2B`, the app's `forgeOrangeFill`), never on raw Forge Orange.
- **One language per account.** Post the `-DE` cut on the German account and the `-EN` cut on the English one; don't post both on one account, because duplicates get throttled.

## Posting

The videos are silent on purpose. Add a sound inside the app when posting (on a business account, from the platform's commercial library), so no music licence is baked into the file. Do add one: Meta reports most Reels views are watched with sound on, and the "85 % watch muted" figure that circulates has no traceable source. The text carries the whole message either way. The report's recommendation for the first 90 days: a founder account, Instagram first, then TikTok, with Shorts as a free cross-post; three to five trainer videos a week; and a caption call to action of "Kommentiere CHECKIN" (or a link in bio) leading to the Free plan. Judge each video by keyword comments, sign-ups and first client invited, not by likes. To test hooks, keep one body and change only the first scene: `PT-FilledItself`, `Coach-SundayCheckins` and `PT-DayInCoaching` are three openings onto the same check-in.
